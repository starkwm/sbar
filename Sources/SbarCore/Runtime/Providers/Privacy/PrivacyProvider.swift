import CoreAudio
import CoreMediaIO
import Foundation

/// Reports whether any process records audio or uses a camera, as the macOS privacy indicators do.
/// Microphone use comes from Core Audio's process objects and camera use from CoreMediaIO. Only
/// properties are read, so macOS does not ask for microphone or camera access.
@MainActor
final class PrivacyProvider {
  private let access: any PrivacyAccess
  private let retryInterval: Duration
  private var observers: [PrivacyProperty: @MainActor () -> Void] = [:]
  private var update: (@MainActor (PrivacyState) -> Void)?
  private var refreshTask: Task<Void, Never>?
  private var generation = UUID()

  init(
    access: any PrivacyAccess = SystemPrivacyAccess(),
    retryInterval: Duration = .seconds(2)
  ) {
    self.access = access
    self.retryInterval = retryInterval
  }

  func start(update: @escaping @MainActor (PrivacyState) -> Void) {
    stop()
    self.update = update
    refresh()
  }

  func stop() {
    generation = UUID()
    refreshTask?.cancel()
    refreshTask = nil
    removeObservers()
    update = nil
  }

  private func refresh() {
    guard let update else { return }

    var required = Set<PrivacyProperty>()
    let state = PrivacyState(
      microphone: readMicrophone(required: &required),
      camera: readCamera(required: &required)
    )

    for property in observers.keys.filter({ !required.contains($0) }) {
      observers.removeValue(forKey: property)?()
    }

    update(state)

    if state.microphone == .unavailable || state.camera == .unavailable {
      scheduleRefresh(after: retryInterval)
    }
  }

  private func readMicrophone(required: inout Set<PrivacyProperty>) -> PrivacyStatus {
    required.formUnion([.audioProcesses, .audioServiceRestarted])
    // Subscribe before reading so a change during the read causes another refresh.
    guard observe(.audioServiceRestarted), observe(.audioProcesses),
      let processes = access.objects(.audioProcesses)
    else { return .unavailable }

    var recording = false

    for process in processes {
      let running = PrivacyProperty.processRunningInput(process)
      let devices = PrivacyProperty.processInputDevices(process)
      required.formUnion([running, devices])
      // A process that exits after the list is read cannot be observed; the list change refreshes.
      guard observe(running), observe(devices), access.flag(running) == true else { continue }

      // Siri records from the speakers without input devices, and macOS shows no indicator for it.
      if access.objects(devices)?.isEmpty != true { recording = true }
    }

    return recording ? .active : .idle
  }

  private func readCamera(required: inout Set<PrivacyProperty>) -> PrivacyStatus {
    required.insert(.cameraDevices)
    guard observe(.cameraDevices), let cameras = access.objects(.cameraDevices) else {
      return .unavailable
    }

    var running = false

    for camera in cameras {
      let property = PrivacyProperty.cameraRunning(camera)
      required.insert(property)

      if observe(property), access.flag(property) == true { running = true }
    }

    return running ? .active : .idle
  }

  private func observe(_ property: PrivacyProperty) -> Bool {
    if observers[property] != nil { return true }

    let generation = generation
    guard
      let cancel = access.observe(
        property,
        changed: { [weak self] in
          guard let self, self.generation == generation, self.observers[property] != nil else {
            return
          }

          if property == .audioServiceRestarted {
            // Core Audio discards object IDs and listeners when its service restarts.
            self.generation = UUID()
            self.removeObservers()
          }

          self.scheduleRefresh()
        }
      )
    else { return false }

    observers[property] = cancel

    return true
  }

  private func scheduleRefresh(after delay: Duration = .milliseconds(50)) {
    refreshTask?.cancel()
    refreshTask = Task { [weak self] in
      do { try await Task.sleep(for: delay) } catch { return }

      guard let self, !Task.isCancelled else { return }

      self.refreshTask = nil
      self.refresh()
    }
  }

  private func removeObservers() {
    let cancellations = Array(observers.values)
    observers.removeAll()

    for cancel in cancellations { cancel() }
  }
}

struct PrivacyProperty: Hashable, Sendable {
  enum Framework: Hashable, Sendable { case coreAudio, coreMediaIO }

  static let audioProcesses = Self(
    framework: .coreAudio,
    object: AudioObjectID(kAudioObjectSystemObject),
    selector: kAudioHardwarePropertyProcessObjectList
  )
  static let audioServiceRestarted = Self(
    framework: .coreAudio,
    object: AudioObjectID(kAudioObjectSystemObject),
    selector: kAudioHardwarePropertyServiceRestarted
  )
  static let cameraDevices = Self(
    framework: .coreMediaIO,
    object: CMIOObjectID(kCMIOObjectSystemObject),
    selector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices)
  )

  static func processRunningInput(_ process: UInt32) -> Self {
    .init(framework: .coreAudio, object: process, selector: kAudioProcessPropertyIsRunningInput)
  }

  static func processInputDevices(_ process: UInt32) -> Self {
    .init(
      framework: .coreAudio,
      object: process,
      selector: kAudioProcessPropertyDevices,
      scope: kAudioObjectPropertyScopeInput
    )
  }

  static func cameraRunning(_ camera: UInt32) -> Self {
    .init(
      framework: .coreMediaIO,
      object: camera,
      selector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere)
    )
  }

  var framework: Framework
  var object: UInt32
  var selector: UInt32
  var scope: UInt32 = kAudioObjectPropertyScopeGlobal

  var audioAddress: AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
      mSelector: selector,
      mScope: scope,
      mElement: kAudioObjectPropertyElementMain
    )
  }

  var cameraAddress: CMIOObjectPropertyAddress {
    CMIOObjectPropertyAddress(
      mSelector: selector,
      mScope: scope,
      mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
    )
  }
}

@MainActor
protocol PrivacyAccess {
  func objects(_ property: PrivacyProperty) -> [UInt32]?
  func flag(_ property: PrivacyProperty) -> Bool?
  func observe(_ property: PrivacyProperty, changed: @escaping @MainActor @Sendable () -> Void)
    -> (@MainActor () -> Void)?
}

@MainActor
private final class SystemPrivacyAccess: PrivacyAccess {
  func objects(_ property: PrivacyProperty) -> [UInt32]? {
    var size: UInt32 = 0
    var status: OSStatus

    switch property.framework {
    case .coreAudio:
      var address = property.audioAddress
      status = AudioObjectGetPropertyDataSize(property.object, &address, 0, nil, &size)
    case .coreMediaIO:
      var address = property.cameraAddress
      status = CMIOObjectGetPropertyDataSize(property.object, &address, 0, nil, &size)
    }

    guard status == noErr else { return nil }

    var objects = [UInt32](repeating: 0, count: Int(size) / MemoryLayout<UInt32>.size)
    guard !objects.isEmpty else { return [] }

    switch property.framework {
    case .coreAudio:
      var address = property.audioAddress
      status = AudioObjectGetPropertyData(property.object, &address, 0, nil, &size, &objects)
    case .coreMediaIO:
      var address = property.cameraAddress
      var used: UInt32 = 0
      status = CMIOObjectGetPropertyData(property.object, &address, 0, nil, size, &used, &objects)
      size = used
    }

    guard status == noErr else { return nil }

    return Array(objects.prefix(Int(size) / MemoryLayout<UInt32>.size))
  }

  func flag(_ property: PrivacyProperty) -> Bool? {
    var value: UInt32 = 0
    var size = UInt32(MemoryLayout<UInt32>.size)
    let status: OSStatus

    switch property.framework {
    case .coreAudio:
      var address = property.audioAddress
      status = AudioObjectGetPropertyData(property.object, &address, 0, nil, &size, &value)
    case .coreMediaIO:
      var address = property.cameraAddress
      var used: UInt32 = 0
      status = CMIOObjectGetPropertyData(property.object, &address, 0, nil, size, &used, &value)
    }

    return status == noErr ? value != 0 : nil
  }

  func observe(_ property: PrivacyProperty, changed: @escaping @MainActor @Sendable () -> Void)
    -> (@MainActor () -> Void)?
  {
    switch property.framework {
    case .coreAudio:
      var address = property.audioAddress
      let listener: AudioObjectPropertyListenerBlock = { @Sendable _, _ in
        Task { @MainActor in changed() }
      }
      guard
        AudioObjectAddPropertyListenerBlock(property.object, &address, .main, listener) == noErr
      else { return nil }

      return {
        var address = property.audioAddress
        AudioObjectRemovePropertyListenerBlock(property.object, &address, .main, listener)
      }
    case .coreMediaIO:
      var address = property.cameraAddress
      let listener: CMIOObjectPropertyListenerBlock = { @Sendable _, _ in
        Task { @MainActor in changed() }
      }
      guard
        CMIOObjectAddPropertyListenerBlock(property.object, &address, .main, listener) == noErr
      else { return nil }

      return {
        var address = property.cameraAddress
        CMIOObjectRemovePropertyListenerBlock(property.object, &address, .main, listener)
      }
    }
  }
}
