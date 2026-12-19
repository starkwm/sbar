import CoreBluetooth
import Foundation
import IOKit

/// Reads Bluetooth device battery levels from the I/O Registry and from the standard Battery
/// Service of Bluetooth Low Energy peripherals that macOS already has connected. It opens only
/// local connections to those peripherals, which leave the system's own connection in place, and
/// never scans.
@MainActor
final class BluetoothBatteryReader: NSObject, CBPeripheralDelegate {
  private static let service = CBUUID(string: "180F")
  private static let level = CBUUID(string: "2A19")

  private let changed: @MainActor () -> Void
  private var peripherals: [UUID: CBPeripheral] = [:]
  private var readings: [UUID: (name: String, level: Int)] = [:]

  /// Battery levels macOS publishes for connected HID peripherals, such as Apple keyboards, mice,
  /// and trackpads, keyed by normalized Bluetooth address.
  static func registryLevels() -> [String: Int] {
    var iterator: io_iterator_t = 0
    guard
      IOServiceGetMatchingServices(
        kIOMainPortDefault,
        IOServiceMatching("AppleDeviceManagementHIDEventService"),
        &iterator
      ) == KERN_SUCCESS
    else { return [:] }
    defer { IOObjectRelease(iterator) }

    var levels: [String: Int] = [:]

    while case let service = IOIteratorNext(iterator), service != 0 {
      defer { IOObjectRelease(service) }

      func property(_ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?
          .takeRetainedValue()
      }

      guard let percent = property("BatteryPercent") as? Int, (0...100).contains(percent),
        let address = property("DeviceAddress") as? String, !address.isEmpty
      else { continue }

      levels[BluetoothBatteries.normalized(address)] = percent
    }

    return levels
  }

  init(changed: @escaping @MainActor () -> Void) {
    self.changed = changed
  }

  /// Levels keyed by peripheral name, which matches the IOBluetooth device name.
  var levels: [String: Int] {
    Dictionary(readings.values.map { ($0.name, $0.level) }, uniquingKeysWith: min)
  }

  func sync(_ central: CBCentralManager) {
    let connected = central.retrieveConnectedPeripherals(withServices: [Self.service])
    let ids = Set(connected.map(\.identifier))

    for (id, peripheral) in peripherals where !ids.contains(id) {
      central.cancelPeripheralConnection(peripheral)
      peripherals[id] = nil
      readings[id] = nil
    }
    for peripheral in connected where peripherals[peripheral.identifier] == nil {
      peripherals[peripheral.identifier] = peripheral
      peripheral.delegate = self
      central.connect(peripheral)
    }
  }

  func reset(_ central: CBCentralManager) {
    for peripheral in peripherals.values {
      peripheral.delegate = nil
      central.cancelPeripheralConnection(peripheral)
    }

    peripherals = [:]
    readings = [:]
  }

  func connectionChanged(_ peripheral: CBPeripheral, connected: Bool) {
    guard peripherals[peripheral.identifier] === peripheral else { return }

    if connected {
      peripheral.discoverServices([Self.service])
    } else {
      // Forget the peripheral so the next sync connects again if macOS still lists it.
      peripherals[peripheral.identifier] = nil
      if readings.removeValue(forKey: peripheral.identifier) != nil { changed() }
    }
  }

  nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
    nonisolated(unsafe) let peripheral = peripheral
    MainActor.assumeIsolated {
      for service in peripheral.services ?? [] where service.uuid == Self.service {
        peripheral.discoverCharacteristics([Self.level], for: service)
      }
    }
  }

  nonisolated func peripheral(
    _ peripheral: CBPeripheral,
    didDiscoverCharacteristicsFor service: CBService,
    error: (any Error)?
  ) {
    nonisolated(unsafe) let peripheral = peripheral
    nonisolated(unsafe) let service = service
    MainActor.assumeIsolated {
      for characteristic in service.characteristics ?? [] where characteristic.uuid == Self.level {
        peripheral.readValue(for: characteristic)
        if characteristic.properties.contains(.notify) {
          peripheral.setNotifyValue(true, for: characteristic)
        }
      }
    }
  }

  nonisolated func peripheral(
    _ peripheral: CBPeripheral,
    didUpdateValueFor characteristic: CBCharacteristic,
    error: (any Error)?
  ) {
    nonisolated(unsafe) let peripheral = peripheral
    nonisolated(unsafe) let characteristic = characteristic
    let failed = error != nil
    MainActor.assumeIsolated {
      guard !failed, characteristic.uuid == Self.level,
        peripherals[peripheral.identifier] === peripheral,
        let byte = characteristic.value?.first, byte <= 100, let name = peripheral.name
      else { return }

      let reading = (name: name, level: Int(byte))
      guard readings[peripheral.identifier].map({ $0 != reading }) ?? true else { return }

      readings[peripheral.identifier] = reading
      changed()
    }
  }
}
