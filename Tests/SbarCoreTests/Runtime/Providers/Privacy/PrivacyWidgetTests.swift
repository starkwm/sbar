import AppKit
import Foundation
import Testing

@testable import SbarCore

@Suite("PrivacyState")
struct PrivacyWidgetTests {
  @Test("text: summarizes both sensors for events and queries")
  func text() {
    #expect(
      PrivacyState(microphone: .active, camera: .active).text == "Microphone and camera in use"
    )
    #expect(PrivacyState(microphone: .active, camera: .idle).text == "Microphone in use")
    #expect(PrivacyState(microphone: .idle, camera: .active).text == "Camera in use")
    #expect(
      PrivacyState(microphone: .idle, camera: .unavailable).text
        == "Microphone and camera not in use"
    )
    #expect(PrivacyState().text == "Privacy indicators unavailable")
  }

  @Test("presentation(for:): each sensor shows its own status with indicator colours by default")
  func sensors() {
    let state = PrivacyState(microphone: .active, camera: .idle)
    let microphone = state.presentation(for: Item(id: "mic", type: .privacy))
    let camera = state.presentation(
      for: Item(id: "camera", type: .privacy, privacy: .init(sensor: .camera))
    )

    #expect(microphone.text == "")
    #expect(microphone.symbol == "mic.fill")
    #expect(microphone.tint == "#FF9F0A")
    #expect(microphone.accessibilityLabel == "Microphone in use")
    #expect(camera.symbol == "video")
    #expect(camera.tint == nil)
    #expect(camera.accessibilityLabel == "Camera not in use")
    #expect(
      PrivacyState(camera: .active).presentation(
        for: Item(id: "camera", type: .privacy, privacy: .init(sensor: .camera))
      ).tint == "#30D158"
    )

    for sensor in PrivacySensor.allCases {
      for status in PrivacyStatus.allCases {
        guard case .system(let name) = sensor.defaultSymbol(for: status) else {
          Issue.record("Expected an SF Symbol")

          continue
        }

        #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
      }
    }
  }

  @Test("presentation(for:): configured symbols, tints, and idle hiding override defaults")
  func overrides() {
    let settings = PrivacyConfiguration(
      symbols: .init(active: .system("record.circle"), idle: .system("circle")),
      tints: ["active": "#FF0000", "idle": "#FFFFFF66"],
      hideWhenIdle: true
    )
    let item = Item(id: "mic", type: .privacy, privacy: settings)
    let active = PrivacyState(microphone: .active).presentation(for: item)
    let idle = PrivacyState(microphone: .idle).presentation(for: item)
    let unavailable = PrivacyState().presentation(for: item)

    #expect(active.symbol == "record.circle")
    #expect(active.tint == "#FF0000")
    #expect(!active.hidden)
    #expect(idle.symbol == "circle")
    #expect(idle.tint == "#FFFFFF66")
    #expect(idle.hidden)
    #expect(unavailable.symbol == "mic.slash")
    #expect(!unavailable.hidden)
    #expect(unavailable.accessibilityLabel == "Microphone status unavailable")

    var plain = item
    plain.symbol = "waveform"

    #expect(PrivacyState(microphone: .active).presentation(for: plain).symbol == "waveform")

    plain.privacy?.showSymbol = false

    #expect(PrivacyState(microphone: .active).presentation(for: plain).symbol == nil)
  }

  @Test("validate(path:): rejects unknown statuses, colours, and symbol keys")
  func validation() throws {
    try PrivacyConfiguration(tints: ["active": "#112233"]).validate(path: "privacy")

    #expect(throws: (any Error).self) {
      try PrivacyConfiguration(tints: ["recording": "#112233"]).validate(path: "privacy")
    }
    #expect(throws: (any Error).self) {
      try PrivacyConfiguration(tints: ["active": "orange"]).validate(path: "privacy")
    }
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(PrivacySymbols.self, from: Data(#"{"recording":"mic"}"#.utf8))
    }
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(PrivacyConfiguration.self, from: Data(#"{"sensor":"screen"}"#.utf8))
    }

    let mismatched = Configuration(
      schemaVersion: Configuration.currentSchemaVersion,
      bar: .init(),
      items: .init(right: [Item(id: "x", type: .text, privacy: .init())])
    )

    #expect(throws: (any Error).self) { try mismatched.validate() }
  }

  @MainActor
  @Test("ProviderRuntime.presentation(for:): templates read both sensors and the selected status")
  func templates() throws {
    let runtime = ProviderRuntime()
    runtime.updateWidgetState(.privacy(.init(microphone: .idle, camera: .active)), for: .privacy)
    let item = Item(
      id: "rec",
      type: .privacy,
      text: "{{#camera}}CAM{{/camera}}{{#microphone}}MIC{{/microphone}} {{status}}"
    )

    #expect(runtime.presentation(for: item)?.text == "CAM idle")

    _ = try TextTemplate(
      "{{#status=active}}on{{/status}}{{^available}}?{{/available}}",
      fields: TextTemplate.fields(for: .privacy),
      allowedValues: TextTemplate.allowedValues(for: .privacy)
    )

    #expect(throws: (any Error).self) {
      try TextTemplate(
        "{{#status=recording}}on{{/status}}",
        fields: TextTemplate.fields(for: .privacy),
        allowedValues: TextTemplate.allowedValues(for: .privacy)
      )
    }
  }
}
