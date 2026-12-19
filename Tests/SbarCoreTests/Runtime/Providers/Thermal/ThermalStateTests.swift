import AppKit
import Foundation
import Testing

@testable import SbarCore

@Suite("ThermalState")
struct ThermalStateTests {
  private let item = Item(id: "thermal", type: .thermal)

  @Test("init(_:): maps every process thermal state")
  func mapping() {
    #expect(ThermalStatus(ProcessInfo.ThermalState.nominal) == .nominal)
    #expect(ThermalStatus(ProcessInfo.ThermalState.fair) == .fair)
    #expect(ThermalStatus(ProcessInfo.ThermalState.serious) == .serious)
    #expect(ThermalStatus(ProcessInfo.ThermalState.critical) == .critical)
  }

  @Test("presentation(for:): hides a nominal state by default and shows pressure with tints")
  func presentation() {
    let nominal = ThermalState().presentation(for: item)

    #expect(nominal.hidden)
    #expect(nominal.text == "Nominal")
    #expect(nominal.tint == nil)

    let serious = ThermalState(status: .serious).presentation(for: item)

    #expect(!serious.hidden)
    #expect(serious.text == "Serious")
    #expect(serious.symbol == "thermometer.high")
    #expect(serious.tint == "#FF9F0A")
    #expect(serious.accessibilityLabel == "Thermal state: Serious")

    let shown = Item(id: "thermal", type: .thermal, thermal: .init(hideWhenNominal: false))

    #expect(!ThermalState().presentation(for: shown).hidden)

    for status in ThermalStatus.allCases {
      guard case .system(let name) = status.defaultSymbol else { continue }

      #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
    }
    #expect(NSImage(systemSymbolName: "leaf.fill", accessibilityDescription: nil) != nil)
  }

  @Test("presentation(for:): Low Power Mode keeps the item visible until pressure takes over")
  func lowPower() {
    let settings = ThermalConfiguration(
      symbols: .init(lowPower: .system("tortoise.fill")),
      tints: ["lowPower": "#88C0D0", "critical": "#BF616A"]
    )
    let item = Item(id: "thermal", type: .thermal, thermal: settings)
    let low = ThermalState(lowPower: true).presentation(for: item)

    #expect(!low.hidden)
    #expect(low.text == "Low Power")
    #expect(low.symbol == "tortoise.fill")
    #expect(low.tint == "#88C0D0")

    let critical = ThermalState(status: .critical, lowPower: true).presentation(for: item)

    #expect(critical.text == "Critical · Low Power")
    #expect(critical.symbol == "flame.fill")
    #expect(critical.tint == "#BF616A")
  }

  @Test("validate(path:): rejects unknown statuses, colours, and symbol keys")
  func validation() throws {
    try ThermalConfiguration(tints: ["lowPower": "#112233"]).validate(path: "thermal")

    #expect(throws: (any Error).self) {
      try ThermalConfiguration(tints: ["hot": "#112233"]).validate(path: "thermal")
    }
    #expect(throws: (any Error).self) {
      try ThermalConfiguration(tints: ["fair": "yellow"]).validate(path: "thermal")
    }
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(ThermalSymbols.self, from: Data(#"{"hot":"flame"}"#.utf8))
    }
  }

  @MainActor
  @Test("ProviderRuntime.presentation(for:): templates expose the status and flags")
  func templates() throws {
    let runtime = ProviderRuntime()
    runtime.updateWidgetState(.thermal(.init(status: .serious, lowPower: true)), for: .thermal)
    let item = Item(
      id: "thermal",
      type: .thermal,
      text: "{{status}}{{#throttled=true}} hot{{/throttled}}{{#lowPower=true}} eco{{/lowPower}}"
    )

    _ = try TextTemplate(
      try #require(item.text),
      fields: TextTemplate.fields(for: .thermal),
      allowedValues: TextTemplate.allowedValues(for: .thermal)
    )

    #expect(runtime.presentation(for: item)?.text == "serious hot eco")
  }
}
