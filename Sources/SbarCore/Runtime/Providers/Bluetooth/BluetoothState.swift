import Foundation

struct BluetoothState: Equatable, Sendable {
  var status: BluetoothStatus = .unavailable
  var devices: [BluetoothDeviceState] = []

  var text: String { presentation(for: Item(id: "bluetooth", type: .bluetooth)).text }

  func presentation(for item: Item) -> WidgetPresentation {
    let settings = item.bluetooth ?? BluetoothConfiguration()
    let label = status.label
    let summary = "Bluetooth \(label)"
    let details =
      status == .connected && !devices.isEmpty
      ? devices.sorted { $0.name == $1.name ? $0.id < $1.id : $0.name < $1.name }.map { device in
        let name = device.name.split(whereSeparator: \.isWhitespace).joined(separator: " ")

        return "\(name.isEmpty ? "Unnamed device" : name) \(label)"
      }.joined(separator: ", ")
      : summary

    return WidgetPresentation(
      text: details,
      symbol: settings.showSymbol == false
        ? nil : item.symbol ?? settings.symbols?.resolve(status) ?? status.defaultSymbol,
      tint: lowest?.isLow(threshold: threshold(for: item)) == true
        ? settings.tints?["lowBattery"] ?? settings.tints?[status.rawValue]
        : settings.tints?[status.rawValue],
      hidden: (status == .off || status == .on) && settings.hideWhenDisconnected == true,
      accessibilityLabel: details
    )
  }

  /// The connected device with the lowest known battery level.
  var lowest: BluetoothDeviceState? {
    guard status == .connected else { return nil }

    return devices.filter { $0.battery != nil }.min {
      $0.battery == $1.battery ? $0.name < $1.name : $0.battery! < $1.battery!
    }
  }

  func threshold(for item: Item) -> Int { item.bluetooth?.lowBatteryThreshold ?? 20 }

  /// Adds battery levels read by address, or by name for Bluetooth Low Energy peripherals whose
  /// Core Bluetooth identifiers do not expose an address.
  func with(batteries: BluetoothBatteries) -> BluetoothState {
    var state = self
    state.devices = devices.map { device in
      var device = device
      device.battery =
        batteries.byAddress[BluetoothBatteries.normalized(device.id)]
        ?? batteries.byName[device.name]
      return device
    }

    return state
  }
}

struct BluetoothDeviceState: Equatable, Sendable {
  var id: String
  var name: String
  /// Battery percentage, when the device reports one.
  var battery: Int?

  func isLow(threshold: Int) -> Bool { battery.map { $0 <= threshold } ?? false }
}

struct BluetoothBatteries: Equatable, Sendable {
  var byAddress: [String: Int] = [:]
  var byName: [String: Int] = [:]

  /// Lowercase colon-separated form, so `38-09-FB-3C-90-00` matches `38:09:fb:3c:90:00`.
  static func normalized(_ address: String) -> String {
    address.lowercased().replacingOccurrences(of: "-", with: ":")
  }
}

enum BluetoothStatus: String, Codable, CaseIterable, Sendable {
  case on, off, connected, unauthorized, unavailable

  var label: String {
    switch self {
    case .unauthorized: "access denied"
    case .on, .off, .connected, .unavailable: rawValue
    }
  }

  var defaultSymbol: ItemSymbol {
    switch self {
    case .on, .connected: "antenna.radiowaves.left.and.right"
    case .off: "antenna.radiowaves.left.and.right.slash"
    case .unauthorized, .unavailable: "exclamationmark.triangle"
    }
  }
}
