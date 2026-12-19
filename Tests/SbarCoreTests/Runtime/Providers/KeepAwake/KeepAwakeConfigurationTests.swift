import Foundation
import Testing

@testable import SbarCore

@Suite("KeepAwakeConfiguration")
struct KeepAwakeConfigurationTests {
  @Test(
    "KeepAwakeDuration.seconds: accepts hours and minutes up to a day",
    arguments: [
      ("15m", 900.0), ("1h", 3600), ("1h30m", 5400), ("90m", 5400), ("24h", 86400),
      ("1440m", 86400),
    ]
  )
  func durations(value: String, seconds: Double) {
    #expect(KeepAwakeDuration.seconds(value) == seconds)
  }

  @Test(
    "KeepAwakeDuration.seconds: rejects empty, zero, oversized, and unitless values",
    arguments: ["", "0m", "0h0m", "25h", "1441m", "30", "1m30s", "h", "1.5h", " 1h"]
  )
  func invalidDurations(value: String) {
    #expect(KeepAwakeDuration.seconds(value) == nil)
  }

  @Test("KeepAwakeDuration.label: rounds remaining time up to the minute")
  func labels() {
    #expect(KeepAwakeDuration.label(1) == "1m")
    #expect(KeepAwakeDuration.label(60) == "1m")
    #expect(KeepAwakeDuration.label(61) == "2m")
    #expect(KeepAwakeDuration.label(3600) == "1h")
    #expect(KeepAwakeDuration.label(3601) == "1h 1m")
    #expect(KeepAwakeDuration.label(5400) == "1h 30m")
  }

  @Test("KeepAwakeRequest.init(action:): parses operations with optional start durations")
  func requests() {
    #expect(KeepAwakeRequest(action: "start") == .init(operation: .start))
    #expect(KeepAwakeRequest(action: "start:1h") == .init(operation: .start, duration: 3600))
    #expect(KeepAwakeRequest(action: "stop") == .init(operation: .stop))
    #expect(KeepAwakeRequest(action: "toggle") == .init(operation: .toggle))

    for value in ["status", "stop:1h", "start:", "start:forever", "pause", "toggle:1h"] {
      #expect(KeepAwakeRequest(action: value) == nil)
    }

    #expect(throws: (any Error).self) {
      try ItemAction(kind: .keepAwake, value: "start:2d").validate(path: "action")
    }
  }

  @Test("resolve: shares duration and display across items and rejects conflicts")
  func resolve() throws {
    let timed = Item(id: "a", type: .keepAwake, keepAwake: .init(duration: "1h", display: true))
    let plain = Item(id: "b", type: .keepAwake)

    #expect(
      try KeepAwakeConfiguration.resolve([timed, plain]) == .init(duration: 3600, display: true)
    )
    #expect(try KeepAwakeConfiguration.resolve([plain]) == .init())

    let conflicting = Item(id: "c", type: .keepAwake, keepAwake: .init(duration: "30m"))
    let configuration = Configuration(
      schemaVersion: Configuration.currentSchemaVersion,
      bar: .init(),
      items: .init(right: [timed, conflicting])
    )

    #expect(
      throws: ConfigurationError.invalidValue(
        path: "keepAwake.duration",
        reason: "Conflicting values in items 'a' and 'c'."
      )
    ) { try configuration.validate() }
  }

  @Test("validate(path:): rejects invalid durations, statuses, colours, and symbol keys")
  func validation() throws {
    try KeepAwakeConfiguration(duration: "45m", tints: ["on": "#A3BE8C"]).validate(
      path: "keepAwake"
    )

    #expect(
      throws: ConfigurationError.invalidValue(
        path: "keepAwake.duration",
        reason: KeepAwakeDuration.requirement
      )
    ) { try KeepAwakeConfiguration(duration: "forever").validate(path: "keepAwake") }
    #expect(throws: (any Error).self) {
      try KeepAwakeConfiguration(tints: ["awake": "#A3BE8C"]).validate(path: "keepAwake")
    }
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(KeepAwakeSymbols.self, from: Data(#"{"awake":"bolt"}"#.utf8))
    }
  }

  @Test("data: schema duration and action patterns match parsing")
  func schema() throws {
    let schema = try #require(
      JSONSerialization.jsonObject(with: ConfigurationSchema.data()) as? [String: Any]
    )
    let definitions = try #require(schema["$defs"] as? [String: Any])
    let keepAwake = try #require(definitions["keepAwake"] as? [String: Any])
    let duration = try #require(
      ((keepAwake["properties"] as? [String: Any])?["duration"] as? [String: Any])?["pattern"]
        as? String
    )
    let action = try #require(definitions["action"] as? [String: Any])
    let rules = try #require(action["allOf"] as? [[String: Any]])
    let rule = try #require(
      rules.first {
        (($0["if"] as? [String: Any])?["properties"] as? [String: [String: String]])?["kind"]?[
          "const"
        ] == "keepAwake"
      }
    )
    let value = try #require(
      (((rule["then"] as? [String: Any])?["properties"] as? [String: Any])?["value"]
        as? [String: Any])?["pattern"] as? String
    )

    // The schema cannot express the one-minute to one-day range, so only check the shapes.
    for sample in ["15m", "1h", "1h30m", "", "30", "1m30s", "h", "1.5h"] {
      let matches = sample.range(of: duration, options: .regularExpression) != nil

      #expect(matches == (KeepAwakeDuration.seconds(sample) != nil))
      #expect(
        (("start:" + sample).range(of: value, options: .regularExpression) != nil)
          == (KeepAwakeRequest(action: "start:" + sample) != nil)
      )
    }
    for sample in ["start", "stop", "toggle", "status", "stop:1h"] {
      #expect(
        (sample.range(of: value, options: .regularExpression) != nil)
          == (KeepAwakeRequest(action: sample) != nil)
      )
    }
  }
}
