import Foundation

struct PrivacyConfiguration: Codable, Equatable, Sendable {
  var sensor: PrivacySensor?
  var symbols: PrivacySymbols?
  var tints: [String: String]?
  var showSymbol: Bool?
  var hideWhenIdle: Bool?

  func validate(path: String) throws {
    try symbols?.validate(path: "\(path).symbols")

    for (key, value) in tints ?? [:] {
      guard PrivacyStatus(rawValue: key) != nil else {
        throw ConfigurationError.invalidValue(
          path: "\(path).tints.\(key)",
          reason: "Unknown privacy status."
        )
      }

      try ItemStyle.validateColor(value, path: "\(path).tints.\(key)")
    }
  }
}

struct PrivacySymbols: Codable, Equatable, Sendable {
  private enum CodingKeys: String, CodingKey, CaseIterable {
    case font, size, active, idle, unavailable
  }

  var font: String?
  var size: Double?
  var active: WidgetSymbol?
  var idle: WidgetSymbol?
  var unavailable: WidgetSymbol?

  func validate(path: String) throws {
    try WidgetSymbol.validateDefaults(font: font, size: size, path: path)

    for (key, symbol) in [("active", active), ("idle", idle), ("unavailable", unavailable)] {
      try symbol?.validate(font: font, path: "\(path).\(key)")
    }
  }

  func resolve(_ status: PrivacyStatus) -> ItemSymbol? {
    let symbol: WidgetSymbol?

    switch status {
    case .active: symbol = active
    case .idle: symbol = idle
    case .unavailable: symbol = unavailable
    }

    return symbol?.resolve(font: font, size: size)
  }
}

extension PrivacySymbols {
  init(from decoder: any Decoder) throws {
    let values = try decoder.singleValueContainer().decode([String: JSONValue].self)
    guard Set(values.keys).isSubset(of: Set(CodingKeys.allCases.map(\.rawValue))) else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Unknown privacy symbol key.")
      )
    }

    let container = try decoder.container(keyedBy: CodingKeys.self)
    font = try container.decodeIfPresent(String.self, forKey: .font)
    size = try container.decodeIfPresent(Double.self, forKey: .size)
    active = try container.decodeIfPresent(WidgetSymbol.self, forKey: .active)
    idle = try container.decodeIfPresent(WidgetSymbol.self, forKey: .idle)
    unavailable = try container.decodeIfPresent(WidgetSymbol.self, forKey: .unavailable)
  }
}
