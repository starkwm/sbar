import Foundation

struct MicrophoneConfiguration: Codable, Equatable, Sendable {
  var symbols: MicrophoneSymbols?
  var tints: [String: String]?
  var showSymbol: Bool?
  var hideWhenUnavailable: Bool?

  func validate(path: String) throws {
    try symbols?.validate(path: "\(path).symbols")

    for (key, value) in tints ?? [:] {
      guard MicrophoneStatus(rawValue: key) != nil else {
        throw ConfigurationError.invalidValue(
          path: "\(path).tints.\(key)",
          reason: "Unknown microphone status."
        )
      }

      try ItemStyle.validateColor(value, path: "\(path).tints.\(key)")
    }
  }
}

struct MicrophoneSymbols: Codable, Equatable, Sendable {
  private enum CodingKeys: String, CodingKey, CaseIterable {
    case font, size, available, muted, fixed, unavailable
  }

  var font: String?
  var size: Double?
  var available: WidgetSymbol?
  var muted: WidgetSymbol?
  var fixed: WidgetSymbol?
  var unavailable: WidgetSymbol?

  func validate(path: String) throws {
    try WidgetSymbol.validateDefaults(font: font, size: size, path: path)

    for (key, symbol) in [
      ("available", available), ("muted", muted), ("fixed", fixed), ("unavailable", unavailable),
    ] {
      try symbol?.validate(font: font, path: "\(path).\(key)")
    }
  }

  func resolve(_ status: MicrophoneStatus) -> ItemSymbol? {
    let symbol =
      switch status {
      case .available: available
      case .muted: muted
      case .fixed: fixed
      case .unavailable: unavailable
      }

    return symbol?.resolve(font: font, size: size)
  }
}

extension MicrophoneSymbols {
  init(from decoder: any Decoder) throws {
    let values = try decoder.singleValueContainer().decode([String: JSONValue].self)
    guard Set(values.keys).isSubset(of: Set(CodingKeys.allCases.map(\.rawValue))) else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Unknown microphone symbol key.")
      )
    }

    let container = try decoder.container(keyedBy: CodingKeys.self)
    font = try container.decodeIfPresent(String.self, forKey: .font)
    size = try container.decodeIfPresent(Double.self, forKey: .size)
    available = try container.decodeIfPresent(WidgetSymbol.self, forKey: .available)
    muted = try container.decodeIfPresent(WidgetSymbol.self, forKey: .muted)
    fixed = try container.decodeIfPresent(WidgetSymbol.self, forKey: .fixed)
    unavailable = try container.decodeIfPresent(WidgetSymbol.self, forKey: .unavailable)
  }
}

/// Native `microphone` action values.
enum MicrophoneOperation: String, CaseIterable, Sendable {
  case mute, unmute, toggle
}
