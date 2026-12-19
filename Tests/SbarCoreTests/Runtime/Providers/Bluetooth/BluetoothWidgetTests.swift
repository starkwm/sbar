import AppKit
import Testing

@testable import SbarCore

@Suite("BluetoothState")
struct BluetoothWidgetTests {
  @Test(
    "presentation(for:): power, connection and permission states have distinct labels and valid symbols"
  )
  func states() {
    let labels: [BluetoothStatus: String] = [
      .on: "Bluetooth on", .off: "Bluetooth off", .connected: "Bluetooth connected",
      .unauthorized: "Bluetooth access denied", .unavailable: "Bluetooth unavailable",
    ]

    for status in BluetoothStatus.allCases {
      let presentation = BluetoothState(status: status).presentation(
        for: Item(id: "bt", type: .bluetooth)
      )

      #expect(presentation.text == labels[status])
      #expect(presentation.accessibilityLabel == presentation.text)
      #expect(presentation.symbol == status.defaultSymbol)

      if case .system(let name) = status.defaultSymbol {
        #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
      }
    }
  }

  @Test(
    "presentation(for:): connected names use a stable order and disappear when Bluetooth is off or inaccessible"
  )
  func devices() {
    var state = BluetoothState(
      status: .connected,
      devices: [
        .init(id: "2", name: "Mouse"), .init(id: "1", name: "Keyboard"),
      ]
    )

    #expect(state.text == "Keyboard connected, Mouse connected")

    state.devices.reverse()

    #expect(state.text == "Keyboard connected, Mouse connected")

    for status in [BluetoothStatus.off, .unauthorized, .unavailable] {
      state.status = status

      #expect(!state.text.contains("Keyboard"))
      #expect(!state.text.contains("Mouse"))
    }

    state = BluetoothState(status: .connected, devices: [.init(id: "1", name: " \n ")])

    #expect(state.text == "Unnamed device connected")
  }

  @Test("presentation(for:): icon-only appearance round trips and retains accessible device names")
  func appearance() throws {
    var item = try JSONDecoder().decode(
      Item.self,
      from: Data(
        ##"{"id":"bt","type":"bluetooth","bluetooth":{"symbols":{"font":"Test","size":18,"connected":{"glyph":"B"}},"tints":{"connected":"#00FF00"},"hideWhenDisconnected":true}}"##
          .utf8
      )
    )
    try Configuration(bar: .init(), items: .init(right: [item])).validate()

    #expect(try JSONDecoder().decode(Item.self, from: JSONEncoder().encode(item)) == item)

    let state = BluetoothState(
      status: .connected,
      devices: [.init(id: "1", name: " Magic\n Keyboard ")]
    )
    let presentation = state.presentation(for: item)

    #expect(presentation.text == "Magic Keyboard connected")
    #expect(presentation.accessibilityLabel == "Magic Keyboard connected")
    #expect(presentation.symbol == .glyph("B", font: "Test", size: 18))
    #expect(presentation.tint == "#00FF00")
    #expect(!presentation.hidden)

    #expect(state.presentation(for: item).text == "Magic Keyboard connected")
    #expect(state.presentation(for: item).accessibilityLabel == "Magic Keyboard connected")

    item.symbol = "star"

    #expect(state.presentation(for: item).symbol == "star")

    item.bluetooth?.showSymbol = false

    #expect(state.presentation(for: item).symbol == nil)
  }

  @Test(
    "presentation(for:): hiding disconnected states keeps access failures visible and empty symbols use defaults"
  )
  func hiding() {
    let item = Item(
      id: "bt",
      type: .bluetooth,
      bluetooth: BluetoothConfiguration(
        symbols: BluetoothSymbols(),
        hideWhenDisconnected: true
      )
    )

    for status in BluetoothStatus.allCases {
      let presentation = BluetoothState(status: status).presentation(for: item)

      #expect(presentation.hidden == (status == .on || status == .off))
      #expect(presentation.symbol == status.defaultSymbol)
    }
  }

  @Test(
    "BluetoothConfiguration.validate: invalid state keys, colors, glyphs and mismatched item settings are rejected"
  )
  func validation() {
    for settings in [
      ##"{"tints":{"offline":"#FFFFFF"}}"##,
      ##"{"tints":{"connected":"blue"}}"##,
      ##"{"symbols":{"online":"star"}}"##,
      ##"{"symbols":{"connected":{"glyph":"B"}}}"##,
      ##"{"symbols":{"font":" "}}"##,
      ##"{"symbols":{"size":7}}"##,
    ] {
      #expect(throws: (any Error).self) {
        let value = try JSONDecoder().decode(BluetoothConfiguration.self, from: Data(settings.utf8))
        try value.validate(path: "bluetooth")
      }
    }

    let configuration = Configuration(
      bar: .init(),
      items: .init(right: [
        Item(id: "text", type: .text, bluetooth: BluetoothConfiguration())
      ])
    )

    #expect(throws: ConfigurationError.self) { try configuration.validate() }
  }

  @Test("with(batteries:): matches registry levels by address and Low Energy levels by name")
  func batteries() {
    let state = BluetoothState(
      status: .connected,
      devices: [
        .init(id: "38-09-FB-3C-90-00", name: "Magic Keyboard"),
        .init(id: "d5-68-62-af-53-87", name: "MX Master 3S"), .init(id: "aa-bb", name: "Speaker"),
      ]
    ).with(
      batteries: BluetoothBatteries(
        byAddress: ["38:09:fb:3c:90:00": 64],
        byName: ["MX Master 3S": 15, "Magic Keyboard": 99]
      )
    )

    #expect(state.devices.map(\.battery) == [64, 15, nil])
    #expect(state.lowest?.name == "MX Master 3S")
    #expect(BluetoothState(status: .on).lowest == nil)
  }

  @MainActor
  @Test("presentation(for:): low batteries use the lowBattery tint and expose template fields")
  func lowBattery() throws {
    let runtime = ProviderRuntime()
    let state = BluetoothState(
      status: .connected,
      devices: [
        .init(id: "1", name: "Keyboard", battery: 64), .init(id: "2", name: "Mouse", battery: 15),
        .init(id: "3", name: "Speaker"),
      ]
    )
    runtime.updateWidgetState(.bluetooth(state), for: .bluetooth)
    let settings = BluetoothConfiguration(
      tints: ["connected": "#8AADF4", "lowBattery": "#ED8796"],
      lowBatteryThreshold: 15
    )
    let item = Item(
      id: "bt",
      type: .bluetooth,
      text:
        "{{#devices}}{{name}}{{#lowBattery=true}}!{{/lowBattery}}{{#battery}} {{battery}}%{{/battery}}{{#separator}}, {{/separator}}{{/devices}} · {{lowestBatteryName}} {{lowestBattery}}",
      bluetooth: settings
    )

    _ = try TextTemplate(
      try #require(item.text),
      fields: TextTemplate.fields(for: .bluetooth),
      allowedValues: TextTemplate.allowedValues(for: .bluetooth)
    )

    #expect(runtime.presentation(for: item)?.text == "Keyboard 64%, Mouse! 15%, Speaker · Mouse 15")
    #expect(runtime.presentation(for: item)?.tint == "#ED8796")

    var raised = item
    raised.bluetooth?.lowBatteryThreshold = 10

    #expect(runtime.presentation(for: raised)?.tint == "#8AADF4")
    #expect(throws: ConfigurationError.self) {
      try BluetoothConfiguration(lowBatteryThreshold: 0).validate(path: "bluetooth")
    }
  }

  @Test("ConfigurationSchema.data: schema exposes Bluetooth settings and every status key")
  func schema() throws {
    let schema = try #require(
      JSONSerialization.jsonObject(with: ConfigurationSchema.data()) as? [String: Any]
    )
    let definitions = try #require(schema["$defs"] as? [String: Any])
    let settings = try #require(definitions["bluetooth"] as? [String: Any])
    let properties = try #require(settings["properties"] as? [String: Any])

    #expect(
      Set(properties.keys) == [
        "symbols", "tints", "showSymbol", "hideWhenDisconnected", "lowBatteryThreshold",
      ]
    )

    for field in ["tints"] {
      let map = try #require(properties[field] as? [String: Any])
      let states = try #require(map["properties"] as? [String: Any])

      #expect(Set(states.keys) == Set(BluetoothStatus.allCases.map(\.rawValue) + ["lowBattery"]))
      #expect(map["additionalProperties"] as? Bool == false)
    }
  }
}
