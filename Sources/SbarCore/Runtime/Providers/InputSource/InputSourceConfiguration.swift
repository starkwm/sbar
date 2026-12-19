import Foundation

struct InputSourceConfiguration: Codable, Equatable, Sendable {
  var symbols: InputSourceSymbols?
  var tints: [String: String]?
  var showSymbol: Bool?
  var hideWhenSingle: Bool?

  func validate(path: String) throws {
    try symbols?.validate(path: "\(path).symbols")

    for (key, value) in tints ?? [:] {
      guard InputSourceStatus(rawValue: key) != nil else {
        throw ConfigurationError.invalidValue(
          path: "\(path).tints.\(key)",
          reason: "Unknown input source status."
        )
      }

      try ItemStyle.validateColor(value, path: "\(path).tints.\(key)")
    }
  }
}

struct InputSourceSymbols: Codable, Equatable, Sendable {
  private enum CodingKeys: String, CodingKey, CaseIterable {
    case font, size, available, unavailable
  }

  var font: String?
  var size: Double?
  var available: WidgetSymbol?
  var unavailable: WidgetSymbol?

  func validate(path: String) throws {
    try WidgetSymbol.validateDefaults(font: font, size: size, path: path)

    for (key, symbol) in [("available", available), ("unavailable", unavailable)] {
      try symbol?.validate(font: font, path: "\(path).\(key)")
    }
  }

  func resolve(_ status: InputSourceStatus) -> ItemSymbol? {
    (status == .available ? available : unavailable)?.resolve(font: font, size: size)
  }
}

extension InputSourceSymbols {
  init(from decoder: any Decoder) throws {
    let values = try decoder.singleValueContainer().decode([String: JSONValue].self)
    guard Set(values.keys).isSubset(of: Set(CodingKeys.allCases.map(\.rawValue))) else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Unknown input source symbol key.")
      )
    }

    let container = try decoder.container(keyedBy: CodingKeys.self)
    font = try container.decodeIfPresent(String.self, forKey: .font)
    size = try container.decodeIfPresent(Double.self, forKey: .size)
    available = try container.decodeIfPresent(WidgetSymbol.self, forKey: .available)
    unavailable = try container.decodeIfPresent(WidgetSymbol.self, forKey: .unavailable)
  }
}

/// Native `inputSource` action values.
enum InputSourceOperation: String, CaseIterable, Sendable {
  case next, previous
}
