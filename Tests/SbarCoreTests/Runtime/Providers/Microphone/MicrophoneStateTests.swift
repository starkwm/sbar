import AppKit
import Foundation
import Testing

@testable import SbarCore

@Suite("MicrophoneState")
struct MicrophoneStateTests {
  private let item = Item(id: "mic", type: .microphone)

  @Test("presentation(for:): shows the level, mute, fixed, and missing input states")
  func presentation() {
    let live = MicrophoneState(name: "MacBook Pro Microphone", level: 60, controllable: true)
    let muted = MicrophoneState(name: "Studio Display", level: 60, muted: true, controllable: true)
    let fixed = MicrophoneState(name: "USB Mic")

    #expect(live.status == .available)
    #expect(live.presentation(for: item).text == "Microphone 60%")
    #expect(live.presentation(for: item).symbol == "mic.fill")
    #expect(
      live.presentation(for: item).accessibilityLabel == "Microphone 60%, MacBook Pro Microphone"
    )
    #expect(muted.status == .muted)
    #expect(muted.presentation(for: item).text == "Microphone muted")
    #expect(muted.presentation(for: item).symbol == "mic.slash.fill")
    #expect(fixed.status == .fixed)
    #expect(fixed.text == "Microphone on")
    #expect(MicrophoneState().status == .unavailable)
    #expect(MicrophoneState().presentation(for: item).text == "No input")
    #expect(!MicrophoneState().presentation(for: item).hidden)

    for status in MicrophoneStatus.allCases {
      guard case .system(let name) = status.defaultSymbol else { continue }

      #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
    }
  }

  @Test("presentation(for:): applies symbols and tints, and hides a missing input when asked")
  func overrides() {
    let settings = MicrophoneConfiguration(
      symbols: .init(muted: .system("mic.badge.xmark")),
      tints: ["muted": "#BF616A"],
      hideWhenUnavailable: true
    )
    let item = Item(id: "mic", type: .microphone, microphone: settings)
    let muted = MicrophoneState(name: "Mic", muted: true, controllable: true)

    #expect(muted.presentation(for: item).symbol == "mic.badge.xmark")
    #expect(muted.presentation(for: item).tint == "#BF616A")
    #expect(MicrophoneState().presentation(for: item).hidden)
  }

  @Test("validate(path:): rejects unknown statuses, colours, symbol keys, and action values")
  func validation() throws {
    #expect(throws: (any Error).self) {
      try MicrophoneConfiguration(tints: ["live": "#112233"]).validate(path: "microphone")
    }
    #expect(throws: (any Error).self) {
      try MicrophoneConfiguration(tints: ["muted": "red"]).validate(path: "microphone")
    }
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(MicrophoneSymbols.self, from: Data(#"{"live":"mic"}"#.utf8))
    }

    for value in MicrophoneOperation.allCases.map(\.rawValue) {
      try ItemAction(kind: .microphone, value: value).validate(path: "action")
    }

    #expect(
      throws: ConfigurationError.invalidValue(
        path: "action.value",
        reason: "Expected mute, unmute, or toggle."
      )
    ) { try ItemAction(kind: .microphone, value: "status").validate(path: "action") }
  }

  @Test("data: action schema accepts the native microphone values")
  func schema() throws {
    let schema = try #require(
      JSONSerialization.jsonObject(with: ConfigurationSchema.data()) as? [String: Any]
    )
    let definitions = try #require(schema["$defs"] as? [String: Any])
    let action = try #require(definitions["action"] as? [String: Any])
    let rules = try #require(action["allOf"] as? [[String: Any]])
    let rule = try #require(
      rules.first {
        (($0["if"] as? [String: Any])?["properties"] as? [String: [String: String]])?["kind"]?[
          "const"
        ] == "microphone"
      }
    )
    let then = try #require(rule["then"] as? [String: Any])
    let values = try #require(
      ((then["properties"] as? [String: Any])?["value"] as? [String: Any])?["enum"] as? [String]
    )

    #expect(Set(values) == Set(MicrophoneOperation.allCases.map(\.rawValue)))
  }

  @MainActor
  @Test("ProviderRuntime.presentation(for:): templates expose the device, level, and mute state")
  func templates() {
    let runtime = ProviderRuntime()
    runtime.updateWidgetState(
      .microphone(.init(name: "Studio Display", level: 40, muted: true, controllable: true)),
      for: .microphone
    )
    let item = Item(
      id: "mic",
      type: .microphone,
      text: "{{name}} {{level}}{{#muted=true}} (muted){{/muted}}"
    )

    #expect(runtime.presentation(for: item)?.text == "Studio Display 40 (muted)")
  }
}
