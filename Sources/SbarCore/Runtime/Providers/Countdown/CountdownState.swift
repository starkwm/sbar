import Foundation

/// Time left until a countdown item's target, computed from the shared clock.
struct CountdownState: Equatable, Sendable {
  var days = 0
  var hours = 0
  var minutes = 0
  var seconds = 0
  var totalSeconds = 0
  var precision: CountdownPrecision = .minutes

  var status: CountdownStatus { totalSeconds > 0 ? .upcoming : .passed }

  init(target: Date, now: Date, precision: CountdownPrecision, timeZone: TimeZone) {
    self.precision = precision
    let interval = target.timeIntervalSince(now)
    guard interval > 0 else { return }

    totalSeconds = Int(interval.rounded(.up))

    // Calendar days keep date targets on whole days across daylight saving changes.
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let parts = calendar.dateComponents(
      [.day, .hour, .minute, .second, .nanosecond],
      from: now,
      to: target
    )
    var values = [parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0]
    let limits = [Int.max, 24, 60, 60]
    let unit = CountdownPrecision.allCases.firstIndex(of: precision)!
    let remainder = values[(unit + 1)...].contains { $0 > 0 } || (parts.nanosecond ?? 0) > 0

    for index in values.indices where index > unit { values[index] = 0 }
    if remainder { values[unit] += 1 }
    for index in stride(from: unit, to: 0, by: -1) where values[index] >= limits[index] {
      values[index] -= limits[index]
      values[index - 1] += 1
    }

    (days, hours, minutes, seconds) = (values[0], values[1], values[2], values[3])
  }

  /// The two largest units down to the precision, such as `12d 4h`, `3h 20m`, or `4m 05s`.
  var text: String {
    guard status == .upcoming else { return "Passed" }

    let units = [(days, "d"), (hours, "h"), (minutes, "m"), (seconds, "s")]
    let last = CountdownPrecision.allCases.firstIndex(of: precision)!
    let first = units[..<last].firstIndex { $0.0 > 0 } ?? last
    var text = "\(units[first].0)\(units[first].1)"

    if first < last, units[first + 1].0 > 0 || first + 1 == 3 {
      let value = units[first + 1].0
      text +=
        " \(first + 1 == 3 ? String(format: "%02d", value) : String(value))\(units[first + 1].1)"
    }

    return text
  }

  func presentation(for item: Item) -> WidgetPresentation {
    let settings = item.countdown

    return WidgetPresentation(
      text: text,
      symbol: settings?.showSymbol == false
        ? nil : item.symbol ?? settings?.symbols?.resolve(status) ?? status.defaultSymbol,
      tint: settings?.tints?[status.rawValue],
      hidden: status == .passed && settings?.hideWhenPassed == true,
      accessibilityLabel: status == .upcoming ? "Countdown: \(text) left" : "Countdown passed"
    )
  }

  func textValues(for item: Item) -> [String: String] {
    [
      "days": String(days), "hours": String(hours), "minutes": String(minutes),
      "seconds": String(seconds), "totalSeconds": String(totalSeconds),
      "status": status.rawValue, "passed": String(status == .passed),
      "target": item.countdown?.target ?? "",
    ]
  }
}

extension Item {
  /// The countdown at `now`, or nil for an item without a valid target.
  func countdownState(at now: Date) -> CountdownState? {
    guard let settings = countdown, let target = settings.resolvedTarget(timeZone: resolvedTimeZone)
    else { return nil }

    return CountdownState(
      target: target,
      now: now,
      precision: settings.precision ?? .minutes,
      timeZone: resolvedTimeZone
    )
  }
}

enum CountdownStatus: String, Codable, CaseIterable, Sendable {
  case upcoming, passed

  var defaultSymbol: ItemSymbol { self == .upcoming ? "hourglass" : "checkmark.circle" }
}
