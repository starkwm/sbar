import Testing

@testable import SbarCore

@Suite("MicrophoneProvider")
@MainActor
struct MicrophoneProviderTests {
  @Test("start: follows the default input and its volume and mute changes")
  func changes() {
    let access = TestMicrophoneAccess()
    let provider = MicrophoneProvider(access: access)
    defer { provider.stop() }
    var state = MicrophoneState()
    provider.start { state = $0 }

    #expect(state == MicrophoneState(name: "Built-in", level: 50, controllable: true))
    #expect(access.deviceObservers == [1])

    access.devices[1]?.muted = true
    access.deviceChanged[1]?()

    #expect(state.muted)

    access.selected = 2
    access.defaultChanged?()

    #expect(state.name == "USB")
    #expect(access.deviceObservers == [2])

    access.selected = nil
    access.defaultChanged?()

    #expect(state == MicrophoneState())
    #expect(access.deviceObservers.isEmpty)
  }

  @Test("perform: uses the mute control when present and repeats safely")
  func muteControl() throws {
    let access = TestMicrophoneAccess()
    let provider = MicrophoneProvider(access: access)

    #expect(try provider.perform(.toggle).muted)
    #expect(try provider.perform(.mute).muted)
    #expect(access.writes == ["mute 1 true"])
    #expect(try !provider.perform(.unmute).muted)
    #expect(access.devices[1]?.level == 0.5)
  }

  @Test("perform: mutes devices without a mute control through their volume and restores it")
  func volumeFallback() throws {
    let access = TestMicrophoneAccess()
    access.selected = 2
    let provider = MicrophoneProvider(access: access)

    let muted = try provider.perform(.mute)

    #expect(muted.muted)
    #expect(muted.status == .muted)
    #expect(access.devices[2]?.level == 0)

    #expect(try !provider.perform(.toggle).muted)
    #expect(access.devices[2]?.level == 0.8)

    access.devices[2]?.level = 0
    _ = try provider.perform(.unmute)

    #expect(access.devices[2]?.level == 0.5)
  }

  @Test("perform: reports missing, fixed, and refusing devices")
  func failures() {
    let access = TestMicrophoneAccess()
    let provider = MicrophoneProvider(access: access)
    access.selected = 3

    #expect { try provider.perform(.mute) } throws: {
      $0.localizedDescription == "Fixed cannot be muted."
    }

    access.selected = 1
    access.refuses = true

    #expect { try provider.perform(.toggle) } throws: {
      $0.localizedDescription == "Could not mute Built-in."
    }

    access.selected = nil

    #expect { try provider.perform(.mute) } throws: {
      $0.localizedDescription == "No input device."
    }
  }

  @Test("stop: removes observers and ignores callbacks from an earlier session")
  func lifecycle() {
    let access = TestMicrophoneAccess()
    let provider = MicrophoneProvider(access: access)
    var updates = 0
    provider.start { _ in updates += 1 }
    let staleDefault = access.defaultChanged
    let staleDevice = access.deviceChanged[1]
    provider.start { _ in updates += 1 }

    #expect(access.defaultObservers == 1)
    #expect(access.deviceObservers == [1])

    staleDefault?()
    staleDevice?()

    #expect(updates == 2)

    provider.stop()

    #expect(access.defaultObservers == 0)
    #expect(access.deviceObservers.isEmpty)
  }

  @Test("ActionRunner.run: native actions mute through the runtime without an item")
  func actions() throws {
    let access = TestMicrophoneAccess()
    let runtime = ProviderRuntime(microphone: MicrophoneProvider(access: access))
    defer { runtime.stop() }
    let actions = ActionRunner()
    actions.microphoneAction = { try runtime.controlMicrophone($0) }

    actions.run(ItemAction(kind: .microphone, value: "toggle"))

    #expect(actions.errorMessage == nil)
    #expect(access.devices[1]?.muted == true)
    #expect(try runtime.controlMicrophone(nil).status == .muted)

    let item = Item(id: "mic", type: .microphone)
    runtime.configure(Configuration(bar: .init(), items: .init(right: [item])))

    #expect(runtime.presentation(for: item)?.text == "Microphone muted")

    actions.run(ItemAction(kind: .microphone, value: "unmute"))

    #expect(runtime.presentation(for: item)?.text == "Microphone 50%")

    runtime.configure(Configuration(bar: .init(), items: .init()))

    #expect(access.defaultObservers == 0)
  }
}

@MainActor
private final class TestMicrophoneAccess: MicrophoneAccess {
  struct Device {
    var name: String
    var level: Double?
    var muted: Bool?
    var canSetLevel = true
  }

  var devices: [UInt32: Device] = [
    1: .init(name: "Built-in", level: 0.5, muted: false),
    2: .init(name: "USB", level: 0.8),
    3: .init(name: "Fixed", canSetLevel: false),
  ]
  var selected: UInt32? = 1
  var refuses = false
  var writes: [String] = []
  var defaultChanged: (@MainActor () -> Void)?
  var deviceChanged: [UInt32: @MainActor () -> Void] = [:]
  var defaultObservers = 0
  var deviceObservers: [UInt32] = []

  func defaultInput() -> MicrophoneDevice? {
    selected.flatMap { id in devices[id].map { MicrophoneDevice(id: id, name: $0.name) } }
  }

  func read(_ device: UInt32) -> MicrophoneReading {
    let value = devices[device]

    return MicrophoneReading(
      level: value?.level,
      muted: value?.muted,
      canMute: value?.muted != nil,
      canSetLevel: value?.canSetLevel ?? false
    )
  }

  func setMuted(_ muted: Bool, on device: UInt32) -> Bool {
    guard !refuses else { return false }

    writes.append("mute \(device) \(muted)")
    devices[device]?.muted = muted

    return true
  }

  func setLevel(_ level: Double, on device: UInt32) -> Bool {
    guard !refuses else { return false }

    writes.append("level \(device) \(level)")
    devices[device]?.level = level

    return true
  }

  func observeDefaultInput(_ changed: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
    defaultObservers += 1
    defaultChanged = changed

    return { self.defaultObservers -= 1 }
  }

  func observe(_ device: UInt32, _ changed: @escaping @MainActor () -> Void)
    -> @MainActor () -> Void
  {
    deviceObservers.append(device)
    deviceChanged[device] = changed

    return { self.deviceObservers.removeAll { $0 == device } }
  }
}
