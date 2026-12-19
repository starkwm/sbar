import CoreAudio
import Foundation

/// Follows the default input device's volume and mute state through Core Audio listeners, and
/// mutes or unmutes it for native actions.
@MainActor
final class MicrophoneProvider {
  private let access: any MicrophoneAccess
  private var cancelDefault: (@MainActor () -> Void)?
  private var cancelDevice: (@MainActor () -> Void)?
  private var observedDevice: UInt32?
  private var update: (@MainActor (MicrophoneState) -> Void)?
  private var generation = UUID()
  /// Input levels saved when muting a device without a mute control, restored on unmute.
  private var savedLevels: [UInt32: Double] = [:]

  init(access: any MicrophoneAccess = SystemMicrophoneAccess()) {
    self.access = access
  }

  func start(update: @escaping @MainActor (MicrophoneState) -> Void) {
    stop()
    self.update = update
    let generation = generation
    cancelDefault = access.observeDefaultInput { [weak self] in
      guard let self, self.generation == generation else { return }

      self.refresh()
    }
    refresh()
  }

  func stop() {
    generation = UUID()
    cancelDefault?()
    cancelDefault = nil
    cancelDevice?()
    cancelDevice = nil
    observedDevice = nil
    update = nil
  }

  /// The default input's current state, read directly so it works without an active item.
  func current() -> MicrophoneState {
    guard let device = access.defaultInput() else { return MicrophoneState() }

    return Self.state(device, access.read(device.id))
  }

  /// Mutes through the device's mute control or, without one, by setting its input volume to zero
  /// and restoring the previous level on unmute. Works without an active item.
  @discardableResult
  func perform(_ operation: MicrophoneOperation) throws -> MicrophoneState {
    guard let device = access.defaultInput() else {
      throw MessageError.message("No input device.")
    }

    let reading = access.read(device.id)
    let muted = Self.state(device, reading).muted
    let target = operation == .toggle ? !muted : operation == .mute

    if target != muted {
      if reading.canMute {
        guard access.setMuted(target, on: device.id) else {
          throw MessageError.message("Could not \(target ? "mute" : "unmute") \(device.name).")
        }
      } else if reading.canSetLevel {
        let level = target ? 0 : savedLevels[device.id] ?? 0.5
        guard access.setLevel(level, on: device.id) else {
          throw MessageError.message("Could not \(target ? "mute" : "unmute") \(device.name).")
        }

        if target, let previous = reading.level, previous > 0 {
          savedLevels[device.id] = previous
        } else if !target {
          savedLevels[device.id] = nil
        }
      } else {
        throw MessageError.message("\(device.name) cannot be muted.")
      }
    }

    let state = current()
    if update != nil { refresh() }

    return state
  }

  private func refresh() {
    let device = access.defaultInput()

    if device?.id != observedDevice {
      cancelDevice?()
      cancelDevice = nil
      observedDevice = device?.id

      if let device {
        let generation = generation
        cancelDevice = access.observe(device.id) { [weak self] in
          guard let self, self.generation == generation, self.observedDevice == device.id else {
            return
          }

          self.refresh()
        }
      }
    }

    update?(device.map { Self.state($0, access.read($0.id)) } ?? MicrophoneState())
  }

  private static func state(_ device: MicrophoneDevice, _ reading: MicrophoneReading)
    -> MicrophoneState
  {
    MicrophoneState(
      name: device.name,
      level: reading.level.map { Int(($0 * 100).rounded()) },
      // Devices without a mute control count as muted at zero input volume.
      muted: reading.muted ?? (reading.canSetLevel && reading.level == 0),
      controllable: reading.canMute || reading.canSetLevel
    )
  }
}

struct MicrophoneDevice: Equatable, Sendable {
  var id: UInt32
  var name: String
}

struct MicrophoneReading: Equatable, Sendable {
  /// Input volume from 0 to 1.
  var level: Double?
  /// The mute control's value, or nil for devices without one.
  var muted: Bool?
  var canMute = false
  var canSetLevel = false
}

@MainActor
protocol MicrophoneAccess {
  func defaultInput() -> MicrophoneDevice?
  func read(_ device: UInt32) -> MicrophoneReading
  func setMuted(_ muted: Bool, on device: UInt32) -> Bool
  func setLevel(_ level: Double, on device: UInt32) -> Bool
  func observeDefaultInput(_ changed: @escaping @MainActor () -> Void) -> @MainActor () -> Void
  func observe(_ device: UInt32, _ changed: @escaping @MainActor () -> Void)
    -> @MainActor () -> Void
}

@MainActor
private final class SystemMicrophoneAccess: MicrophoneAccess {
  /// The main element, then the first two channels for devices with per-channel volume only.
  private static let elements: [UInt32] = [kAudioObjectPropertyElementMain, 1, 2]

  func defaultInput() -> MicrophoneDevice? {
    var address = Self.address(kAudioHardwarePropertyDefaultInputDevice, scope: .global)
    var device = AudioObjectID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    guard
      AudioObjectGetPropertyData(
        AudioObjectID(kAudioObjectSystemObject),
        &address,
        0,
        nil,
        &size,
        &device
      ) == noErr, device != kAudioObjectUnknown
    else { return nil }

    var nameAddress = Self.address(kAudioObjectPropertyName, scope: .global)
    var name: Unmanaged<CFString>?
    var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    let status = AudioObjectGetPropertyData(device, &nameAddress, 0, nil, &nameSize, &name)
    // kAudioObjectPropertyName transfers ownership of its CFString to the caller.
    let resolved = status == noErr ? name?.takeRetainedValue() as String? : nil

    return MicrophoneDevice(id: device, name: resolved ?? "Input device")
  }

  func read(_ device: UInt32) -> MicrophoneReading {
    var reading = MicrophoneReading()
    var address = Self.address(kAudioDevicePropertyMute)

    if AudioObjectHasProperty(device, &address) {
      var value: UInt32 = 0
      var size = UInt32(MemoryLayout<UInt32>.size)

      if AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr {
        reading.muted = value != 0
        reading.canMute = Self.settable(device, &address)
      }
    }

    var levels: [Double] = []

    for element in Self.elements {
      var address = Self.address(kAudioDevicePropertyVolumeScalar, element: element)
      var value: Float32 = 0
      var size = UInt32(MemoryLayout<Float32>.size)
      guard AudioObjectHasProperty(device, &address),
        AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr,
        value.isFinite
      else { continue }

      levels.append(Double(min(1, max(0, value))))
      reading.canSetLevel = reading.canSetLevel || Self.settable(device, &address)
      if element == kAudioObjectPropertyElementMain { break }
    }

    if !levels.isEmpty { reading.level = levels.reduce(0, +) / Double(levels.count) }

    return reading
  }

  func setMuted(_ muted: Bool, on device: UInt32) -> Bool {
    var address = Self.address(kAudioDevicePropertyMute)
    var value: UInt32 = muted ? 1 : 0

    return AudioObjectSetPropertyData(
      device,
      &address,
      0,
      nil,
      UInt32(MemoryLayout<UInt32>.size),
      &value
    ) == noErr
  }

  func setLevel(_ level: Double, on device: UInt32) -> Bool {
    var changed = false

    for element in Self.elements {
      var address = Self.address(kAudioDevicePropertyVolumeScalar, element: element)
      var value = Float32(level)
      guard AudioObjectHasProperty(device, &address), Self.settable(device, &address) else {
        continue
      }

      changed =
        AudioObjectSetPropertyData(
          device,
          &address,
          0,
          nil,
          UInt32(MemoryLayout<Float32>.size),
          &value
        ) == noErr || changed
      if element == kAudioObjectPropertyElementMain, changed { break }
    }

    return changed
  }

  func observeDefaultInput(_ changed: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
    Self.listen(
      AudioObjectID(kAudioObjectSystemObject),
      [Self.address(kAudioHardwarePropertyDefaultInputDevice, scope: .global)],
      changed
    )
  }

  func observe(_ device: UInt32, _ changed: @escaping @MainActor () -> Void)
    -> @MainActor () -> Void
  {
    Self.listen(
      device,
      [Self.address(kAudioDevicePropertyMute)]
        + Self.elements.map { Self.address(kAudioDevicePropertyVolumeScalar, element: $0) },
      changed
    )
  }

  private enum Scope { case global, input }

  private static func address(
    _ selector: AudioObjectPropertySelector,
    scope: Scope = .input,
    element: UInt32 = kAudioObjectPropertyElementMain
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
      mSelector: selector,
      mScope: scope == .input ? kAudioDevicePropertyScopeInput : kAudioObjectPropertyScopeGlobal,
      mElement: element
    )
  }

  private static func settable(_ device: UInt32, _ address: inout AudioObjectPropertyAddress)
    -> Bool
  {
    var settable: DarwinBoolean = false

    return AudioObjectIsPropertySettable(device, &address, &settable) == noErr
      && settable.boolValue
  }

  private static func listen(
    _ object: AudioObjectID,
    _ addresses: [AudioObjectPropertyAddress],
    _ changed: @escaping @MainActor () -> Void
  ) -> @MainActor () -> Void {
    let listener: AudioObjectPropertyListenerBlock = { @Sendable _, _ in
      Task { @MainActor in changed() }
    }
    var installed: [AudioObjectPropertyAddress] = []

    for var address in addresses
    where AudioObjectHasProperty(object, &address)
      && AudioObjectAddPropertyListenerBlock(object, &address, .main, listener) == noErr
    {
      installed.append(address)
    }

    return {
      for var address in installed {
        AudioObjectRemovePropertyListenerBlock(object, &address, .main, listener)
      }
    }
  }
}
