import AppKit
import Foundation
import Testing

@testable import SbarCore

@Suite("InputSourceState")
struct InputSourceWidgetTests {
  private let british = InputSource(
    id: "com.apple.keylayout.British",
    name: "British",
    languages: ["en-GB", "en"]
  )
  private let pinyin = InputSource(
    id: "com.apple.inputmethod.SCIM.ITABC",
    name: "Pinyin - Simplified",
    languages: ["zh-Hans"]
  )

  @Test("abbreviation: uses the primary language in capitals, or the name without one")
  func abbreviation() {
    #expect(british.abbreviation == "EN")
    #expect(pinyin.abbreviation == "ZH")
    #expect(InputSource(id: "latn", name: "Hindi", languages: ["hi_Latn"]).abbreviation == "HI")
    #expect(InputSource(id: "custom", name: "Custom").abbreviation == "Custom")
  }

  @Test("presentation(for:): shows the language with the full name for accessibility")
  func presentation() {
    let state = InputSourceState(current: british, sources: [british, pinyin])
    let presentation = state.presentation(for: Item(id: "input", type: .inputSource))

    #expect(state.text == "EN")
    #expect(presentation.text == "EN")
    #expect(presentation.symbol == "keyboard")
    #expect(presentation.accessibilityLabel == "Input source: British")
    #expect(!presentation.hidden)

    let unavailable = InputSourceState().presentation(for: Item(id: "input", type: .inputSource))

    #expect(unavailable.text == "Unavailable")
    #expect(unavailable.symbol == "exclamationmark.triangle")
    #expect(unavailable.accessibilityLabel == "Input source unavailable")

    for status in InputSourceStatus.allCases {
      guard case .system(let name) = status.defaultSymbol else { continue }

      #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
    }
  }

  @Test("presentation(for:): hides a single enabled source only when asked")
  func hideWhenSingle() {
    let settings = InputSourceConfiguration(
      symbols: .init(available: .system("globe")),
      tints: ["available": "#88C0D0"],
      hideWhenSingle: true
    )
    let item = Item(id: "input", type: .inputSource, inputSource: settings)
    let single = InputSourceState(current: british, sources: [british]).presentation(for: item)

    #expect(single.hidden)
    #expect(single.symbol == "globe")
    #expect(single.tint == "#88C0D0")
    #expect(
      !InputSourceState(current: british, sources: [british, pinyin]).presentation(for: item).hidden
    )
    #expect(!InputSourceState().presentation(for: item).hidden)
    #expect(
      !InputSourceState(current: british, sources: [british]).presentation(
        for: Item(id: "input", type: .inputSource)
      ).hidden
    )
  }

  @Test("validate(path:): rejects unknown statuses, colours, symbol keys, and action values")
  func validation() throws {
    #expect(throws: (any Error).self) {
      try InputSourceConfiguration(tints: ["selected": "#112233"]).validate(path: "inputSource")
    }
    #expect(throws: (any Error).self) {
      try InputSourceConfiguration(tints: ["available": "blue"]).validate(path: "inputSource")
    }
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(InputSourceSymbols.self, from: Data(#"{"selected":"globe"}"#.utf8))
    }

    try ItemAction(kind: .inputSource, value: "next").validate(path: "action")
    try ItemAction(kind: .inputSource, value: "previous").validate(path: "action")

    #expect(
      throws: ConfigurationError.invalidValue(
        path: "action.value",
        reason: "Expected next or previous."
      )
    ) { try ItemAction(kind: .inputSource, value: "toggle").validate(path: "action") }
  }

  @Test("data: action schema accepts the native input source values")
  func schema() throws {
    let schema = try #require(
      JSONSerialization.jsonObject(with: ConfigurationSchema.data()) as? [String: Any]
    )
    let definitions = try #require(schema["$defs"] as? [String: Any])
    let action = try #require(definitions["action"] as? [String: Any])
    let properties = try #require(action["properties"] as? [String: Any])
    let kind = try #require(properties["kind"] as? [String: Any])
    let kinds = try #require(kind["enum"] as? [String])
    let rules = try #require(action["allOf"] as? [[String: Any]])
    let rule = try #require(
      rules.first {
        (($0["if"] as? [String: Any])?["properties"] as? [String: [String: String]])?["kind"]?[
          "const"
        ] == "inputSource"
      }
    )
    let then = try #require(rule["then"] as? [String: Any])
    let values = try #require(
      ((then["properties"] as? [String: Any])?["value"] as? [String: Any])?["enum"] as? [String]
    )

    #expect(Set(kinds) == Set(ItemAction.Kind.allCases.map(\.rawValue)))
    #expect(Set(values) == Set(InputSourceOperation.allCases.map(\.rawValue)))
  }

  @MainActor
  @Test("ProviderRuntime.presentation(for:): templates expose the name, identifier, and count")
  func templates() {
    let runtime = ProviderRuntime()
    runtime.updateWidgetState(
      .inputSource(.init(current: british, sources: [british, pinyin])),
      for: .inputSource
    )
    let item = Item(
      id: "input",
      type: .inputSource,
      text: "{{name}} ({{language}}, {{count}}){{#status=unavailable}}!{{/status}}"
    )

    #expect(runtime.presentation(for: item)?.text == "British (EN, 2)")
  }
}
