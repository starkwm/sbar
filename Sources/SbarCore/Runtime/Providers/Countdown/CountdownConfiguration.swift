import Foundation

struct CountdownConfiguration: Codable, Equatable, Sendable {
  /// An ISO 8601 date such as `2027-01-01`, or a date and time such as `2027-01-01T09:00`, with
  /// optional seconds and UTC offset.
  var target: String
  var precision: CountdownPrecision?
  var symbols: CountdownSymbols?
  var tints: [String: String]?
  var showSymbol: Bool?
  var hideWhenPassed: Bool?

  func validate(path: String) throws {
    guard Self.date(target, timeZone: .gmt) != nil else {
      throw ConfigurationError.invalidValue(
        path: "\(path).target",
        reason: "Expected an ISO 8601 date such as 2027-01-01 or 2027-01-01T09:00."
      )
    }

    try symbols?.validate(path: "\(path).symbols")

    for (key, value) in tints ?? [:] {
      guard CountdownStatus(rawValue: key) != nil else {
        throw ConfigurationError.invalidValue(
          path: "\(path).tints.\(key)",
          reason: "Unknown countdown status."
        )
      }

      try ItemStyle.validateColor(value, path: "\(path).tints.\(key)")
    }
  }

  /// The target instant. A date alone means midnight; values without an offset use `timeZone`.
  func resolvedTarget(timeZone: TimeZone) -> Date? { Self.date(target, timeZone: timeZone) }

  static func date(_ value: String, timeZone: TimeZone) -> Date? {
    let pattern = /^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2})(?::(\d{2}))?(Z|[+-]\d{2}:\d{2})?)?$/
    guard let match = value.wholeMatch(of: pattern) else { return nil }

    var zone = timeZone
    if let offset = match.7 {
      let sign = offset.first == "-" ? -1 : 1
      let parts =
        offset == "Z" ? [0, 0] : offset.dropFirst().split(separator: ":").compactMap { Int($0) }
      guard parts.count == 2, parts[0] <= 18, parts[1] < 60,
        let fixed = TimeZone(secondsFromGMT: sign * (parts[0] * 3600 + parts[1] * 60))
      else { return nil }

      zone = fixed
    }

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let components = DateComponents(
      year: Int(match.1),
      month: Int(match.2),
      day: Int(match.3),
      hour: match.4.flatMap { Int($0) } ?? 0,
      minute: match.5.flatMap { Int($0) } ?? 0,
      second: match.6.flatMap { Int($0) } ?? 0
    )
    guard (components.hour ?? 0) < 24, (components.minute ?? 0) < 60,
      (components.second ?? 0) < 60, let date = calendar.date(from: components)
    else { return nil }

    // Reject dates that roll over, such as February 30, rather than shifting them.
    let resolved = calendar.dateComponents([.year, .month, .day], from: date)
    guard resolved.year == components.year, resolved.month == components.month,
      resolved.day == components.day
    else { return nil }

    return date
  }
}

/// The smallest unit a countdown shows. The remaining time rounds up to it, so a countdown never
/// reads zero before the target passes.
enum CountdownPrecision: String, Codable, CaseIterable, Sendable {
  case days, hours, minutes, seconds
}

struct CountdownSymbols: Codable, Equatable, Sendable {
  private enum CodingKeys: String, CodingKey, CaseIterable {
    case font, size, upcoming, passed
  }

  var font: String?
  var size: Double?
  var upcoming: WidgetSymbol?
  var passed: WidgetSymbol?

  func validate(path: String) throws {
    try WidgetSymbol.validateDefaults(font: font, size: size, path: path)

    for (key, symbol) in [("upcoming", upcoming), ("passed", passed)] {
      try symbol?.validate(font: font, path: "\(path).\(key)")
    }
  }

  func resolve(_ status: CountdownStatus) -> ItemSymbol? {
    (status == .upcoming ? upcoming : passed)?.resolve(font: font, size: size)
  }
}

extension CountdownSymbols {
  init(from decoder: any Decoder) throws {
    let values = try decoder.singleValueContainer().decode([String: JSONValue].self)
    guard Set(values.keys).isSubset(of: Set(CodingKeys.allCases.map(\.rawValue))) else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Unknown countdown symbol key.")
      )
    }

    let container = try decoder.container(keyedBy: CodingKeys.self)
    font = try container.decodeIfPresent(String.self, forKey: .font)
    size = try container.decodeIfPresent(Double.self, forKey: .size)
    upcoming = try container.decodeIfPresent(WidgetSymbol.self, forKey: .upcoming)
    passed = try container.decodeIfPresent(WidgetSymbol.self, forKey: .passed)
  }
}
