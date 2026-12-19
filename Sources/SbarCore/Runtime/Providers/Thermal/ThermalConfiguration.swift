import Foundation

struct ThermalConfiguration: Codable, Equatable, Sendable {
  var symbols: ThermalSymbols?
  var tints: [String: String]?
  var showSymbol: Bool?
  var hideWhenNominal: Bool?

  /// Tint keys: each thermal status plus `lowPower`.
  static let tintKeys = Set(ThermalStatus.allCases.map(\.rawValue) + ["lowPower"])

  func validate(path: String) throws {
    try symbols?.validate(path: "\(path).symbols")

    for (key, value) in tints ?? [:] {
      guard Self.tintKeys.contains(key) else {
        throw ConfigurationError.invalidValue(
          path: "\(path).tints.\(key)",
          reason: "Unknown thermal status."
        )
      }

      try ItemStyle.validateColor(value, path: "\(path).tints.\(key)")
    }
  }
}

struct ThermalSymbols: Codable, Equatable, Sendable {
  private enum CodingKeys: String, CodingKey, CaseIterable {
    case font, size, nominal, fair, serious, critical, lowPower
  }

  var font: String?
  var size: Double?
  var nominal: WidgetSymbol?
  var fair: WidgetSymbol?
  var serious: WidgetSymbol?
  var critical: WidgetSymbol?
  var lowPower: WidgetSymbol?

  func validate(path: String) throws {
    try WidgetSymbol.validateDefaults(font: font, size: size, path: path)

    for (key, symbol) in [
      ("nominal", nominal), ("fair", fair), ("serious", serious), ("critical", critical),
      ("lowPower", lowPower),
    ] {
      try symbol?.validate(font: font, path: "\(path).\(key)")
    }
  }

  func resolve(_ status: ThermalStatus) -> ItemSymbol? {
    let symbol =
      switch status {
      case .nominal: nominal
      case .fair: fair
      case .serious: serious
      case .critical: critical
      }

    return symbol?.resolve(font: font, size: size)
  }

  func resolveLowPower() -> ItemSymbol? { lowPower?.resolve(font: font, size: size) }
}

extension ThermalSymbols {
  init(from decoder: any Decoder) throws {
    let values = try decoder.singleValueContainer().decode([String: JSONValue].self)
    guard Set(values.keys).isSubset(of: Set(CodingKeys.allCases.map(\.rawValue))) else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Unknown thermal symbol key.")
      )
    }

    let container = try decoder.container(keyedBy: CodingKeys.self)
    font = try container.decodeIfPresent(String.self, forKey: .font)
    size = try container.decodeIfPresent(Double.self, forKey: .size)
    nominal = try container.decodeIfPresent(WidgetSymbol.self, forKey: .nominal)
    fair = try container.decodeIfPresent(WidgetSymbol.self, forKey: .fair)
    serious = try container.decodeIfPresent(WidgetSymbol.self, forKey: .serious)
    critical = try container.decodeIfPresent(WidgetSymbol.self, forKey: .critical)
    lowPower = try container.decodeIfPresent(WidgetSymbol.self, forKey: .lowPower)
  }
}
