import Foundation

struct KeepAwakeState: Equatable, Sendable {
  var active = false
  var display = false
  /// The wall-clock end of a timed session; nil while off or until stopped.
  var expiresAt: Date?
  var now = Date()

  var status: KeepAwakeStatus { active ? .on : .off }

  var remainingSeconds: Int? {
    guard active, let expiresAt else { return nil }

    return max(0, Int(expiresAt.timeIntervalSince(now).rounded(.up)))
  }

  var remaining: String { remainingSeconds.map(KeepAwakeDuration.label) ?? "" }

  var text: String {
    guard active else { return "Off" }

    return remaining.isEmpty ? "Awake" : "Awake \(remaining)"
  }

  func presentation(for item: Item) -> WidgetPresentation {
    let settings = item.keepAwake ?? KeepAwakeConfiguration()
    let label =
      active
      ? remainingSeconds.map { "Keeping the Mac awake, \(KeepAwakeDuration.label($0)) left" }
        ?? "Keeping the Mac awake until turned off"
      : "Keep awake off"

    return WidgetPresentation(
      text: remaining,
      symbol: settings.showSymbol == false
        ? nil : item.symbol ?? settings.symbols?.resolve(status) ?? status.defaultSymbol,
      tint: settings.tints?[status.rawValue],
      hidden: !active && settings.hideWhenOff == true,
      accessibilityLabel: label
    )
  }

  var textValues: [String: String] {
    [
      "status": status.rawValue, "active": String(active), "remaining": remaining,
      "remainingSeconds": remainingSeconds.map(String.init) ?? "",
      "indefinite": String(active && expiresAt == nil), "display": String(display),
    ]
  }

  func jsonValue() -> JSONValue {
    .object([
      "status": .string(status.rawValue), "active": .bool(active), "display": .bool(display),
      "remainingSeconds": remainingSeconds.map { .number(Double($0)) } ?? .null,
      "expiresAt": expiresAt.map { .string($0.ISO8601Format()) } ?? .null,
    ])
  }
}

enum KeepAwakeStatus: String, Codable, CaseIterable, Sendable {
  case on, off

  var defaultSymbol: ItemSymbol { self == .on ? "cup.and.saucer.fill" : "cup.and.saucer" }
}
