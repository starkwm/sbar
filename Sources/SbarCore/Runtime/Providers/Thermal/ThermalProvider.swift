import Foundation

/// Follows the system thermal state and Low Power Mode through process info notifications.
@MainActor
final class ThermalProvider {
  private let access: any ThermalAccess
  private var cancel: (@MainActor () -> Void)?
  private var update: (@MainActor (ThermalState) -> Void)?
  private var generation = UUID()

  init(access: any ThermalAccess = SystemThermalAccess()) {
    self.access = access
  }

  func start(update: @escaping @MainActor (ThermalState) -> Void) {
    stop()
    self.update = update
    let generation = generation
    cancel = access.observe { [weak self] in
      guard let self, self.generation == generation else { return }

      self.update?(self.access.read())
    }
    update(access.read())
  }

  func stop() {
    generation = UUID()
    cancel?()
    cancel = nil
    update = nil
  }
}

@MainActor
protocol ThermalAccess {
  func read() -> ThermalState
  func observe(_ changed: @escaping @MainActor () -> Void) -> @MainActor () -> Void
}

@MainActor
private final class SystemThermalAccess: ThermalAccess {
  func read() -> ThermalState {
    let info = ProcessInfo.processInfo

    return ThermalState(
      status: ThermalStatus(info.thermalState),
      lowPower: info.isLowPowerModeEnabled
    )
  }

  func observe(_ changed: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
    let center = NotificationCenter.default
    // Both notifications arrive on arbitrary threads; the main queue serializes them.
    let tokens = [
      ProcessInfo.thermalStateDidChangeNotification,
      Notification.Name.NSProcessInfoPowerStateDidChange,
    ].map { name in
      center.addObserver(forName: name, object: nil, queue: .main) { _ in
        MainActor.assumeIsolated { changed() }
      }
    }

    return { for token in tokens { center.removeObserver(token) } }
  }
}
