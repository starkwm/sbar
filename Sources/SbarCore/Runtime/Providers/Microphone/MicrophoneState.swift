import Foundation

struct MicrophoneState: Equatable, Sendable {
  /// The default input device's name, or nil without an input device.
  var name: String?
  /// Input volume as a percentage, when the device reports one.
  var level: Int?
  var muted = false
  /// Whether sbar can mute the device, through its mute control or its input volume.
  var controllable = false

  var status: MicrophoneStatus {
    if name == nil { return .unavailable }
    if muted { return .muted }

    return controllable ? .available : .fixed
  }

  var text: String {
    switch status {
    case .unavailable: "No input"
    case .muted: "Microphone muted"
    case .available, .fixed: level.map { "Microphone \($0)%" } ?? "Microphone on"
    }
  }

  func presentation(for item: Item) -> WidgetPresentation {
    let settings = item.microphone ?? MicrophoneConfiguration()

    return WidgetPresentation(
      text: text,
      symbol: settings.showSymbol == false
        ? nil : item.symbol ?? settings.symbols?.resolve(status) ?? status.defaultSymbol,
      tint: settings.tints?[status.rawValue],
      hidden: status == .unavailable && settings.hideWhenUnavailable == true,
      accessibilityLabel: name.map { "\(text), \($0)" } ?? text
    )
  }

  var textValues: [String: String] {
    [
      "name": name ?? "", "level": level.map(String.init) ?? "", "muted": String(muted),
      "status": status.rawValue, "available": String(name != nil),
    ]
  }

  func jsonValue() -> JSONValue {
    .object([
      "status": .string(status.rawValue), "muted": .bool(muted),
      "level": level.map { .number(Double($0)) } ?? .null,
      "name": name.map(JSONValue.string) ?? .null,
    ])
  }
}

enum MicrophoneStatus: String, Codable, CaseIterable, Sendable {
  case available, muted, fixed, unavailable

  var defaultSymbol: ItemSymbol {
    switch self {
    case .available, .fixed: "mic.fill"
    case .muted: "mic.slash.fill"
    case .unavailable: "mic.slash"
    }
  }
}
