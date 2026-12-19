import Foundation

struct PrivacyState: Equatable, Sendable {
  var microphone: PrivacyStatus = .unavailable
  var camera: PrivacyStatus = .unavailable

  var text: String {
    switch (microphone, camera) {
    case (.active, .active): "Microphone and camera in use"
    case (.active, _): "Microphone in use"
    case (_, .active): "Camera in use"
    case (.unavailable, .unavailable): "Privacy indicators unavailable"
    default: "Microphone and camera not in use"
    }
  }

  func status(of sensor: PrivacySensor) -> PrivacyStatus {
    sensor == .camera ? camera : microphone
  }

  func presentation(for item: Item) -> WidgetPresentation {
    let settings = item.privacy ?? PrivacyConfiguration()
    let sensor = settings.sensor ?? .microphone
    let status = status(of: sensor)
    let label: String

    switch status {
    case .active: label = "\(sensor.label) in use"
    case .idle: label = "\(sensor.label) not in use"
    case .unavailable: label = "\(sensor.label) status unavailable"
    }

    return WidgetPresentation(
      text: "",
      symbol: settings.showSymbol == false
        ? nil
        : item.symbol ?? settings.symbols?.resolve(status) ?? sensor.defaultSymbol(for: status),
      tint: settings.tints?[status.rawValue] ?? (status == .active ? sensor.activeTint : nil),
      hidden: status == .idle && settings.hideWhenIdle == true,
      accessibilityLabel: label
    )
  }

  func textValues(for item: Item) -> [String: String] {
    let status = status(of: item.privacy?.sensor ?? .microphone)

    return [
      "status": status.rawValue, "active": String(status == .active),
      "available": String(status != .unavailable), "microphone": String(microphone == .active),
      "camera": String(camera == .active),
    ]
  }
}

enum PrivacySensor: String, Codable, CaseIterable, Sendable {
  case microphone, camera

  var label: String { self == .camera ? "Camera" : "Microphone" }

  /// The colours of the macOS recording indicators.
  var activeTint: String { self == .camera ? "#30D158" : "#FF9F0A" }

  func defaultSymbol(for status: PrivacyStatus) -> ItemSymbol {
    let name = self == .camera ? "video" : "mic"

    switch status {
    case .active: return .system("\(name).fill")
    case .idle: return .system(name)
    case .unavailable: return .system("\(name).slash")
    }
  }
}

enum PrivacyStatus: String, Codable, CaseIterable, Sendable {
  case active, idle, unavailable
}
