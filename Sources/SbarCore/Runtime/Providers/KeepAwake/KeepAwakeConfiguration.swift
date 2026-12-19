import Foundation

struct KeepAwakeConfiguration: Codable, Equatable, Sendable {
  /// Settings shared by every keepAwake item, because they control one system assertion.
  static func resolve(_ items: [Item]) throws -> KeepAwakeSettings {
    let settings = items.filter { $0.type == .keepAwake }.map { ($0.id, $0.keepAwake ?? Self()) }

    func shared<T: Equatable>(_ key: KeyPath<Self, T?>, _ name: String) throws -> T? {
      let supplied = settings.compactMap { id, value in value[keyPath: key].map { (id, $0) } }

      if let first = supplied.first, let conflict = supplied.first(where: { $0.1 != first.1 }) {
        throw ConfigurationError.invalidValue(
          path: "keepAwake.\(name)",
          reason: "Conflicting values in items '\(first.0)' and '\(conflict.0)'."
        )
      }

      return supplied.first?.1
    }

    return KeepAwakeSettings(
      duration: try shared(\.duration, "duration").flatMap(KeepAwakeDuration.seconds),
      display: try shared(\.display, "display") ?? false
    )
  }

  var duration: String?
  var display: Bool?
  var symbols: KeepAwakeSymbols?
  var tints: [String: String]?
  var showSymbol: Bool?
  var hideWhenOff: Bool?

  func validate(path: String) throws {
    if let duration, KeepAwakeDuration.seconds(duration) == nil {
      throw ConfigurationError.invalidValue(
        path: "\(path).duration",
        reason: KeepAwakeDuration.requirement
      )
    }

    try symbols?.validate(path: "\(path).symbols")

    for (key, value) in tints ?? [:] {
      guard KeepAwakeStatus(rawValue: key) != nil else {
        throw ConfigurationError.invalidValue(
          path: "\(path).tints.\(key)",
          reason: "Unknown keep awake status."
        )
      }

      try ItemStyle.validateColor(value, path: "\(path).tints.\(key)")
    }
  }
}

struct KeepAwakeSettings: Equatable, Sendable {
  /// Seconds a session lasts when toggled on without a duration; nil keeps the Mac awake until
  /// stopped. `start` without a duration always lasts until stopped.
  var duration: Double?
  /// Whether the display stays on too, rather than only preventing idle system sleep.
  var display = false
}

struct KeepAwakeSymbols: Codable, Equatable, Sendable {
  private enum CodingKeys: String, CodingKey, CaseIterable { case font, size, on, off }

  var font: String?
  var size: Double?
  var on: WidgetSymbol?
  var off: WidgetSymbol?

  func validate(path: String) throws {
    try WidgetSymbol.validateDefaults(font: font, size: size, path: path)

    for (key, symbol) in [("on", on), ("off", off)] {
      try symbol?.validate(font: font, path: "\(path).\(key)")
    }
  }

  func resolve(_ status: KeepAwakeStatus) -> ItemSymbol? {
    (status == .on ? on : off)?.resolve(font: font, size: size)
  }
}

extension KeepAwakeSymbols {
  init(from decoder: any Decoder) throws {
    let values = try decoder.singleValueContainer().decode([String: JSONValue].self)
    guard Set(values.keys).isSubset(of: Set(CodingKeys.allCases.map(\.rawValue))) else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Unknown keep awake symbol key.")
      )
    }

    let container = try decoder.container(keyedBy: CodingKeys.self)
    font = try container.decodeIfPresent(String.self, forKey: .font)
    size = try container.decodeIfPresent(Double.self, forKey: .size)
    on = try container.decodeIfPresent(WidgetSymbol.self, forKey: .on)
    off = try container.decodeIfPresent(WidgetSymbol.self, forKey: .off)
  }
}

/// Durations written as hours and minutes, such as `15m`, `1h`, or `1h30m`.
enum KeepAwakeDuration {
  static let requirement = "Expected hours and minutes such as 15m, 1h, or 1h30m, up to 24h."

  static func seconds(_ value: String) -> Double? {
    guard
      let match = value.wholeMatch(of: /(?:(\d{1,2})h)?(?:(\d{1,4})m)?/),
      match.output.1 != nil || match.output.2 != nil
    else { return nil }

    let minutes =
      (match.output.1.flatMap { Int($0) } ?? 0) * 60 + (match.output.2.flatMap { Int($0) } ?? 0)
    guard (1...1440).contains(minutes) else { return nil }

    return Double(minutes * 60)
  }

  /// Remaining time rounded up to the minute, such as `1h 5m` or `42m`.
  static func label(_ seconds: Int) -> String {
    let minutes = (seconds + 59) / 60

    return minutes >= 60
      ? "\(minutes / 60)h" + (minutes % 60 == 0 ? "" : " \(minutes % 60)m") : "\(minutes)m"
  }
}

enum KeepAwakeOperation: String, CaseIterable, Sendable {
  case status, start, stop, toggle
}

/// A keep awake control, written as an operation with an optional duration such as `start:1h`.
struct KeepAwakeRequest: Equatable, Sendable {
  var operation: KeepAwakeOperation
  var duration: Double?

  init(operation: KeepAwakeOperation, duration: Double? = nil) {
    self.operation = operation
    self.duration = duration
  }

  /// Parses an action value: `start`, `stop`, `toggle`, or `start:<duration>`.
  init?(action value: String) {
    let parts = value.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
      .map(String.init)
    guard let operation = parts.first.flatMap(KeepAwakeOperation.init), operation != .status else {
      return nil
    }

    if parts.count == 2 {
      guard operation == .start, let duration = KeepAwakeDuration.seconds(parts[1]) else {
        return nil
      }

      self.init(operation: operation, duration: duration)
    } else {
      self.init(operation: operation)
    }
  }
}
