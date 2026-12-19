import AppKit
import Foundation
import Testing

@testable import SbarCore

@Suite("CountdownState")
struct CountdownStateTests {
  private let london = TimeZone(identifier: "Europe/London")!
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  private static let formats: [(Double, CountdownPrecision, String)] = [
    (12 * 86400 + 4 * 3600 + 59, .minutes, "12d 4h"),
    (3 * 3600 + 19 * 60 + 1, .minutes, "3h 20m"),
    (3 * 3600, .minutes, "3h"),
    (44 * 60 + 30, .minutes, "45m"),
    (59 * 60 + 30, .minutes, "1h"),
    (0.2, .minutes, "1m"),
    (4 * 60 + 5, .seconds, "4m 05s"),
    (4 * 60, .seconds, "4m 00s"),
    (42, .seconds, "42s"),
    (5 * 3600 + 1, .hours, "6h"),
    (23 * 3600 + 1, .hours, "1d"),
    (2 * 86400 + 1, .days, "3d"),
    (0, .minutes, "Passed"),
    (-60, .seconds, "Passed"),
  ]

  private func text(_ seconds: TimeInterval, _ precision: CountdownPrecision) -> String {
    CountdownState(
      target: now.addingTimeInterval(seconds),
      now: now,
      precision: precision,
      timeZone: .gmt
    ).text
  }

  @Test(
    "text: shows the two largest units and rounds up to the precision",
    arguments: CountdownStateTests.formats
  )
  func formatting(seconds: Double, precision: CountdownPrecision, expected: String) {
    #expect(text(seconds, precision) == expected)
  }

  @Test("init(target:now:precision:timeZone:): counts calendar days across a clock change")
  func daylightSaving() throws {
    // British Summer Time ends on 25 October 2026, so that day lasts 25 hours.
    let settings = CountdownConfiguration(target: "2026-10-27")
    let start = try #require(CountdownConfiguration.date("2026-10-24", timeZone: london))
    let target = try #require(settings.resolvedTarget(timeZone: london))
    let state = CountdownState(target: target, now: start, precision: .hours, timeZone: london)

    #expect(target.timeIntervalSince(start) == 3 * 86400 + 3600)
    #expect(state.text == "3d")
    #expect(state.totalSeconds == 3 * 86400 + 3600)
  }

  @Test("date(_:timeZone:): reads dates, times, and offsets, and rejects invalid values")
  func parsing() throws {
    let midnight = try #require(CountdownConfiguration.date("2027-01-01", timeZone: london))
    let offset = try #require(
      CountdownConfiguration.date("2027-01-01T09:30:15+05:30", timeZone: london)
    )

    #expect(midnight == Date(timeIntervalSince1970: 1_798_761_600))
    #expect(offset == Date(timeIntervalSince1970: 1_798_761_600 + 4 * 3600 + 15))
    #expect(
      CountdownConfiguration.date("2027-01-01T09:00Z", timeZone: london)
        == Date(timeIntervalSince1970: 1_798_761_600 + 9 * 3600)
    )

    for invalid in [
      "2027-02-30", "2027-13-01", "2027-01-01T24:00", "2027-01-01T09:60", "2027-01-01 09:00",
      "01/01/2027", "2027-01-01T09:00+25:00", "",
    ] {
      #expect(CountdownConfiguration.date(invalid, timeZone: london) == nil, "\(invalid)")
    }
  }

  @Test("presentation(for:): hides a passed countdown only when asked")
  func presentation() {
    let upcoming = CountdownState(target: now + 90, now: now, precision: .minutes, timeZone: .gmt)
    let passed = CountdownState(target: now, now: now, precision: .minutes, timeZone: .gmt)
    let item = Item(id: "launch", type: .countdown, countdown: .init(target: "2027-01-01"))
    let hiding = Item(
      id: "launch",
      type: .countdown,
      countdown: .init(
        target: "2027-01-01",
        symbols: .init(passed: .system("party.popper")),
        tints: ["passed": "#A3BE8C"],
        hideWhenPassed: true
      )
    )

    #expect(upcoming.presentation(for: item).symbol == "hourglass")
    #expect(upcoming.presentation(for: item).accessibilityLabel == "Countdown: 2m left")
    #expect(!passed.presentation(for: item).hidden)
    #expect(passed.presentation(for: item).accessibilityLabel == "Countdown passed")
    #expect(passed.presentation(for: hiding).hidden)
    #expect(passed.presentation(for: hiding).symbol == "party.popper")
    #expect(passed.presentation(for: hiding).tint == "#A3BE8C")

    for status in CountdownStatus.allCases {
      guard case .system(let name) = status.defaultSymbol else { continue }

      #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
    }
  }

  @Test("validate(path:): requires a valid target and known tint and symbol keys")
  func validation() throws {
    let decoder = JSONDecoder()
    let valid = try decoder.decode(
      Item.self,
      from: Data(
        #"{"id":"c","type":"countdown","timeZone":"Asia/Tokyo","countdown":{"target":"2027-01-01"}}"#
          .utf8
      )
    )

    try Configuration(bar: .init(), items: .init(right: [valid])).validate()

    for (json, path) in [
      (#"{"id":"c","type":"countdown"}"#, "items.right[0].countdown"),
      (
        #"{"id":"c","type":"countdown","countdown":{"target":"soon"}}"#,
        "items.right[0].countdown.target"
      ),
      (
        ##"{"id":"c","type":"countdown","countdown":{"target":"2027-01-01","tints":{"late":"#112233"}}}"##,
        "items.right[0].countdown.tints.late"
      ),
    ] {
      let item = try decoder.decode(Item.self, from: Data(json.utf8))

      #expect {
        try Configuration(bar: .init(), items: .init(right: [item])).validate()
      } throws: { error in
        guard case ConfigurationError.invalidValue(let actual, _) = error else { return false }

        return actual == path
      }
    }

    #expect(throws: DecodingError.self) {
      try decoder.decode(CountdownSymbols.self, from: Data(#"{"late":"clock"}"#.utf8))
    }
  }

  @MainActor
  @Test("ProviderRuntime.presentation(for:): computes each item from the shared clock")
  func runtime() throws {
    let runtime = ProviderRuntime()
    defer { runtime.stop() }
    let past = Item(
      id: "past",
      type: .countdown,
      text: "{{#passed=true}}Done {{target}}{{/passed}}",
      countdown: .init(target: "2000-01-01T00:00Z")
    )
    let future = Item(
      id: "future",
      type: .countdown,
      text: "{{status}} {{days}}",
      countdown: .init(target: "2999-01-01", precision: .days)
    )

    _ = try TextTemplate(
      try #require(past.text),
      fields: TextTemplate.fields(for: .countdown),
      allowedValues: TextTemplate.allowedValues(for: .countdown)
    )
    runtime.configure(Configuration(bar: .init(), items: .init(right: [past, future])))

    #expect(runtime.presentation(for: past)?.text == "Done 2000-01-01T00:00Z")
    #expect(runtime.presentation(for: future)?.text.hasPrefix("upcoming ") == true)
  }
}
