import AppKit
import OSLog
import SwiftUI

@MainActor
final class BarCoordinator: NSObject {
  let providers: ProviderRuntime
  let actions: ActionRunner
  let events: EventBus
  private(set) var controlError: String?

  private var server: ControlServer?

  private let store: ConfigurationStore
  private let barSpace = BarSpace()
  private var panels: [CGDirectDisplayID: BarPanel] = [:]
  private var isStarted = false
  private var sleeping = false

  private var localMouseMonitor: Any?
  private var globalMouseMonitor: Any?

  init(
    store: ConfigurationStore,
    providers: ProviderRuntime,
    actions: ActionRunner,
    events: EventBus
  ) {
    self.providers = providers
    self.actions = actions
    self.events = events
    self.store = store

    super.init()
  }

  func start() {
    guard !isStarted else { return }

    isStarted = true
    sleeping = false

    NotificationCenter.default.addObserver(
      self,
      selector: #selector(screenParametersDidChange),
      name: NSApplication.didChangeScreenParametersNotification,
      object: nil
    )

    let workspace = NSWorkspace.shared.notificationCenter
    workspace.addObserver(
      self,
      selector: #selector(willSleep),
      name: NSWorkspace.willSleepNotification,
      object: nil
    )
    workspace.addObserver(
      self,
      selector: #selector(didWake),
      name: NSWorkspace.didWakeNotification,
      object: nil
    )

    localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [
      .mouseMoved, .leftMouseDragged, .rightMouseDragged,
    ]) { [weak self] event in
      if let self {
        for panel in self.panels.values { panel.updateMousePassthrough() }
      }

      return event
    }

    globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [
      .mouseMoved, .leftMouseDragged, .rightMouseDragged,
    ]) { [weak self] _ in
      MainActor.assumeIsolated {
        if let self {
          for panel in self.panels.values { panel.updateMousePassthrough() }
        }
      }
    }

    store.startObserving()
    store.configurationDidChange = { [weak self] in
      self?.updatePanels()
      self?.events.emit(RuntimeEvent(kind: .configuration, name: "configuration", value: nil))
    }

    actions.pomodoroAction = { [weak providers] operation in
      guard let providers else { throw MessageError.message("No active pomodoro item.") }
      try providers.controlPomodoro(operation)
    }
    actions.keepAwakeAction = { [weak providers] request in
      guard let providers else { throw MessageError.message("No active keepAwake item.") }
      _ = try providers.controlKeepAwake(request)
    }
    actions.microphoneAction = { [weak providers] operation in
      try providers?.controlMicrophone(operation)
    }
    actions.inputSourceAction = { [weak providers] operation in
      try providers?.controlInputSource(operation)
    }

    providers.onValueChange = { [weak self] name, value in
      self?.events.emit(RuntimeEvent(kind: .provider, name: name, value: .string(value)))
    }

    let router = ControlRouter(store: store, providers: providers, events: events, actions: actions)
    let server = ControlServer(
      path: store.configurationURL.deletingLastPathComponent().appending(path: "control.sock").path,
      onStop: { Task { @MainActor in NSApp.terminate(nil) } },
      handler: { request in await router.handle(request) }
    )
    events.onEvent = { [weak server] event in
      if let data = try? JSONEncoder().encode(event),
        let value = try? JSONDecoder().decode(JSONValue.self, from: data)
      {
        server?.publish(ControlResponse(value: value))
      }
    }

    do {
      try server.start()
      self.server = server
    } catch {
      controlError = error.localizedDescription
      Logger(subsystem: "com.starkwm.sbar", category: "control").error(
        "Control server failed: \(error.localizedDescription, privacy: .public)"
      )
    }

    providers.startObservingSpaces { [weak self] in self?.updatePanels() }
  }

  func stop() {
    NotificationCenter.default.removeObserver(self)
    NSWorkspace.shared.notificationCenter.removeObserver(self)

    if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
    if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }

    localMouseMonitor = nil
    globalMouseMonitor = nil

    server?.stop()
    server = nil
    events.onEvent = nil

    actions.stop()
    providers.onValueChange = nil
    providers.stop()

    store.stopObserving()
    store.configurationDidChange = nil

    for panel in panels.values { panel.close() }

    panels.removeAll()
    barSpace.stop()
    isStarted = false
  }

  @objc private func screenParametersDidChange() {
    updatePanels()
  }

  @objc private func willSleep() {
    sleeping = true
    providers.stop()
    actions.stop()
  }

  @objc private func didWake() {
    sleeping = false
    providers.startObservingSpaces { [weak self] in self?.updatePanels() }
  }

  private func updatePanels() {
    guard isStarted, !sleeping, let spacesState = providers.spacesState else { return }

    let configuration = store.configuration
    providers.configure(configuration)

    // The first screen is the primary display; NSScreen.main follows the key window.
    let screens: [NSScreen]

    switch configuration.bar.displays {
    case .all: screens = NSScreen.screens
    case .main: screens = Array(NSScreen.screens.prefix(1))
    case .selected:
      screens = NSScreen.screens.filter { screen in
        guard
          let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        else { return false }

        return configuration.bar.displayIDs?.contains(id.uint32Value) == true
      }
    }

    var remaining = panels
    var updated: [CGDirectDisplayID: BarPanel] = [:]

    for screen in screens {
      guard
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
      else { continue }

      let identifier = number.uint32Value
      let displayUUID = CGDisplayCreateUUIDFromDisplayID(identifier).map {
        CFUUIDCreateString(nil, $0.takeRetainedValue()) as String
      }
      // The persistent bar Space can overlay fullscreen apps despite AppKit's collection behavior.
      guard !spacesState.isFullscreen(displayUUID: displayUUID) else { continue }

      let frame = BarPlacement.frame(
        screenFrame: screen.frame,
        visibleFrame: screen.visibleFrame,
        settings: configuration.bar
      )

      let layout = BarWindowLayout(
        screenFrame: screen.frame,
        barFrame: frame,
        position: configuration.bar.position,
        shadow: configuration.bar.shadow ?? false,
        cornerRadius: configuration.theme?.cornerRadius ?? 0
      )
      let panel = remaining.removeValue(forKey: identifier) ?? BarPanel(contentRect: layout.frame)
      panel.barLayout = layout
      panel.setFrame(layout.frame, display: true)

      switch configuration.bar.windowLevel ?? .floating {
      case .floating: panel.level = .floating
      case .statusBar: panel.level = .statusBar
      case .screenSaver: panel.level = .screenSaver
      }

      panel.passesThroughEmptyRegions = configuration.bar.mousePassThrough ?? false

      let notch = BarPlacement.notch(
        screenFrame: screen.frame,
        leftArea: screen.auxiliaryTopLeftArea,
        rightArea: screen.auxiliaryTopRightArea,
        panelFrame: frame
      )
      let hostingView = NSHostingView(
        rootView: BarWindowView(
          configuration: configuration,
          layout: layout,
          notch: notch,
          hitRegionsChanged: { [weak panel] regions in
            panel?.hitRegions = regions
            panel?.updateMousePassthrough()
          }
        ).environment(providers).environment(actions).environment(\.barDisplayUUID, displayUUID)
      )
      hostingView.safeAreaRegions = []
      panel.contentView = hostingView
      panel.hasShadow = layout.hasNativeShadow
      panel.orderFrontRegardless()

      if panel.hasShadow {
        // Recompute the native shadow after rendering a new background or corner radius.
        panel.displayIfNeeded()
        panel.invalidateShadow()
      }

      barSpace.addWindow(panel.windowNumber)
      panel.updateMousePassthrough()
      updated[identifier] = panel
    }

    for panel in remaining.values { panel.close() }

    panels = updated
  }
}
