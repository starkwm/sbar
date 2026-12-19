import AppKit
import IOKit.pwr_mgt

/// Holds one power assertion while keep awake is on. Timed sessions end at a wall-clock deadline,
/// checked each minute and after wake, so time asleep counts toward the session.
@MainActor
final class KeepAwakeProvider: NSObject {
  private let assertions: any KeepAwakeAssertions
  private let now: () -> Date
  private let sleep: @MainActor (Duration) async throws -> Void
  private let notifications: NotificationCenter
  private var settings: KeepAwakeSettings?
  private var assertion: UInt32?
  private var assertionDisplay = false
  private var expiresAt: Date?
  private var update: ((KeepAwakeState) -> Void)?
  private var task: Task<Void, Never>?
  private var generation = 0

  init(
    assertions: any KeepAwakeAssertions = SystemKeepAwakeAssertions(),
    now: @escaping () -> Date = Date.init,
    sleep: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
    notifications: NotificationCenter = NSWorkspace.shared.notificationCenter
  ) {
    self.assertions = assertions
    self.now = now
    self.sleep = sleep
    self.notifications = notifications
    super.init()
  }

  var state: KeepAwakeState {
    KeepAwakeState(
      active: assertion != nil,
      display: settings?.display ?? false,
      expiresAt: assertion == nil ? nil : expiresAt,
      now: now()
    )
  }

  /// Applies shared settings. An active session survives reloads; a display change takes effect
  /// immediately by replacing the assertion.
  func configure(_ settings: KeepAwakeSettings, update: @escaping (KeepAwakeState) -> Void) {
    if self.settings == nil {
      notifications.addObserver(
        self,
        selector: #selector(didWake),
        name: NSWorkspace.didWakeNotification,
        object: nil
      )
    }

    self.settings = settings
    self.update = update

    if assertion != nil, assertionDisplay != settings.display { try? hold() }

    reconcile()
  }

  @discardableResult
  func perform(_ request: KeepAwakeRequest) throws -> KeepAwakeState {
    guard let settings else { throw MessageError.message("No active keepAwake item.") }

    switch request.operation {
    case .status: break
    case .start: try start(for: request.duration)
    case .stop: release()
    case .toggle:
      if assertion == nil {
        try start(for: request.duration ?? settings.duration)
      } else {
        release()
      }
    }

    reconcile()

    return state
  }

  func stop() {
    release()
    generation += 1
    task?.cancel()
    task = nil
    notifications.removeObserver(self)
    settings = nil
    update = nil
  }

  private func start(for duration: Double?) throws {
    try hold()
    expiresAt = duration.map { now().addingTimeInterval($0) }
  }

  private func hold() throws {
    let display = settings?.display ?? false
    guard let created = assertions.create(display: display) else {
      throw MessageError.message("Could not keep the Mac awake.")
    }

    if let assertion { assertions.release(assertion) }

    assertion = created
    assertionDisplay = display
  }

  private func release() {
    if let assertion { assertions.release(assertion) }

    assertion = nil
    expiresAt = nil
  }

  /// Ends an expired session, publishes, and schedules the next minute change or the deadline.
  private func reconcile() {
    if let expiresAt, now() >= expiresAt { release() }

    update?(state)
    generation += 1
    task?.cancel()
    task = nil
    guard let remaining = state.remainingSeconds else { return }

    // Wake when the rounded-up minute label changes, which is also the deadline in the last minute.
    let delay = remaining % 60 == 0 ? 60 : remaining % 60
    let generation = generation
    let sleep = sleep
    task = Task { [weak self] in
      do { try await sleep(.seconds(delay)) } catch { return }
      guard !Task.isCancelled, let self, self.generation == generation else { return }

      self.reconcile()
    }
  }

  @objc private func didWake(_ notification: Notification) {
    reconcile()
  }
}

@MainActor
protocol KeepAwakeAssertions {
  /// Prevents idle system sleep, and idle display sleep too when `display` is true.
  func create(display: Bool) -> UInt32?
  func release(_ assertion: UInt32)
}

@MainActor
private final class SystemKeepAwakeAssertions: KeepAwakeAssertions {
  func create(display: Bool) -> UInt32? {
    var assertion = IOPMAssertionID(0)
    let type =
      display
      ? kIOPMAssertionTypePreventUserIdleDisplaySleep : kIOPMAssertionTypePreventUserIdleSystemSleep
    let result = IOPMAssertionCreateWithName(
      type as CFString,
      IOPMAssertionLevel(kIOPMAssertionLevelOn),
      "sbar keep awake" as CFString,
      &assertion
    )

    return result == kIOReturnSuccess ? assertion : nil
  }

  func release(_ assertion: UInt32) {
    IOPMAssertionRelease(assertion)
  }
}
