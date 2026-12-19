import Testing

@testable import SbarCore

@Suite("PrivacyProvider")
@MainActor
struct PrivacyProviderTests {
  @Test("start: recording processes and running cameras light their sensors as they change")
  func changes() async throws {
    let access = TestPrivacyAccess()
    let provider = PrivacyProvider(access: access)
    defer { provider.stop() }
    var state = PrivacyState()
    provider.start { state = $0 }

    #expect(state == PrivacyState(microphone: .idle, camera: .idle))

    access.flags[.processRunningInput(21)] = true
    access.emit(.processRunningInput(21))
    try await waitUntil { state.microphone == .active }

    #expect(state.microphone == .active)

    access.flags[.cameraRunning(31)] = true
    access.emit(.cameraRunning(31))
    try await waitUntil { state.camera == .active }

    #expect(state == PrivacyState(microphone: .active, camera: .active))

    access.flags[.processRunningInput(21)] = false
    access.flags[.cameraRunning(31)] = false
    access.emit(.cameraRunning(31))
    try await waitUntil { state == PrivacyState(microphone: .idle, camera: .idle) }

    #expect(state == PrivacyState(microphone: .idle, camera: .idle))
  }

  @Test(
    "start: input without devices, as Siri listens to the speakers, does not count as recording"
  )
  func deviceless() {
    let access = TestPrivacyAccess()
    access.flags[.processRunningInput(22)] = true
    access.objects[.processInputDevices(22)] = []
    let provider = PrivacyProvider(access: access)
    defer { provider.stop() }
    var state = PrivacyState()
    provider.start { state = $0 }

    #expect(state.microphone == .idle)

    access.objects[.processInputDevices(22)] = nil
    provider.start { state = $0 }

    #expect(state.microphone == .active)
  }

  @Test("start: process and camera list changes replace only obsolete listeners")
  func listChanges() async throws {
    let access = TestPrivacyAccess()
    let provider = PrivacyProvider(access: access)
    defer { provider.stop() }
    var state = PrivacyState()
    provider.start { state = $0 }

    #expect(access.observers.count == 8)

    access.objects[.audioProcesses] = [22, 23]
    access.flags[.processRunningInput(23)] = true
    access.objects[.processInputDevices(23)] = [12]
    access.objects[.cameraDevices] = []
    access.emit(.audioProcesses)
    try await waitUntil { state == PrivacyState(microphone: .active, camera: .idle) }

    #expect(state == PrivacyState(microphone: .active, camera: .idle))
    #expect(access.observers[.processRunningInput(21)] == nil)
    #expect(access.observers[.cameraRunning(31)] == nil)
    #expect(access.observers[.processRunningInput(23)] != nil)
    #expect(access.installations[.processRunningInput(22)] == 1)
    #expect(access.observers.count == 7)
  }

  @Test(
    "start: failed list reads and subscriptions recover without another hardware event",
    arguments: [0, 1]
  )
  func recovery(failure: Int) async throws {
    let access = TestPrivacyAccess()

    if failure == 0 {
      access.failures.insert(.cameraDevices)
    } else {
      access.objects[.audioProcesses] = nil
    }

    let provider = PrivacyProvider(access: access, retryInterval: .milliseconds(10))
    defer { provider.stop() }
    var state = PrivacyState()
    provider.start { state = $0 }

    #expect(state.microphone == (failure == 0 ? .idle : .unavailable))
    #expect(state.camera == (failure == 0 ? .unavailable : .idle))

    access.failures.removeAll()
    access.objects[.audioProcesses] = [21, 22]
    try await waitUntil { state == PrivacyState(microphone: .idle, camera: .idle) }

    #expect(state == PrivacyState(microphone: .idle, camera: .idle))
    #expect(access.observers.count == 8)
  }

  @Test("start: bursts coalesce, stop removes listeners, and callbacks cannot cross sessions")
  func lifecycle() async throws {
    let access = TestPrivacyAccess()
    let provider = PrivacyProvider(access: access)
    defer { provider.stop() }
    var updates = 0
    provider.start { _ in updates += 1 }
    let stale = access.observers[.audioProcesses]

    for _ in 0..<5 { access.emit(.audioProcesses) }

    try await waitUntil { updates >= 2 }

    #expect(updates == 2)

    access.emit(.cameraDevices)
    provider.stop()

    #expect(access.observers.isEmpty)

    stale?()
    try await Task.sleep(for: .milliseconds(100))

    #expect(updates == 2)

    provider.start { _ in updates += 1 }
    stale?()
    try await Task.sleep(for: .milliseconds(100))

    #expect(updates == 3)
  }

  @Test("start: Core Audio restarts reestablish listeners and discard earlier callbacks")
  func serviceRestart() async throws {
    let access = TestPrivacyAccess()
    let provider = PrivacyProvider(access: access)
    defer { provider.stop() }
    var updates = 0
    provider.start { _ in updates += 1 }
    let stale = access.observers[.processRunningInput(21)]
    access.emit(.audioServiceRestarted)

    #expect(access.observers.isEmpty)

    try await waitUntil { access.observers.count == 8 }

    #expect(access.installations.values.allSatisfy { $0 == 2 })

    stale?()
    try await Task.sleep(for: .milliseconds(100))

    #expect(updates == 2)
  }

  @Test("ProviderRuntime.configure: items share one monitor that stops with the last item")
  func runtime() async throws {
    let access = TestPrivacyAccess()
    let runtime = ProviderRuntime(privacy: PrivacyProvider(access: access))
    defer { runtime.stop() }
    let microphone = Item(id: "mic", type: .privacy)
    let camera = Item(id: "camera", type: .privacy, privacy: .init(sensor: .camera))
    let configuration = Configuration(bar: .init(), items: .init(right: [microphone, camera]))
    runtime.configure(configuration)
    runtime.configure(configuration)

    #expect(access.installations.values.allSatisfy { $0 == 1 })
    #expect(runtime.presentation(for: camera)?.symbol == "video")

    access.flags[.cameraRunning(31)] = true
    access.emit(.cameraRunning(31))
    try await waitUntil { runtime.presentation(for: camera)?.symbol == "video.fill" }

    #expect(runtime.presentation(for: microphone)?.symbol == "mic")
    #expect(runtime.sharedValues[.privacy] == "Camera in use")

    runtime.configure(Configuration(bar: .init(), items: .init()))

    #expect(access.observers.isEmpty)
    #expect(runtime.sharedValues[.privacy] == nil)
  }
}

@MainActor
private final class TestPrivacyAccess: PrivacyAccess {
  var objects: [PrivacyProperty: [UInt32]] = [
    .audioProcesses: [21, 22],
    .processInputDevices(21): [12],
    .processInputDevices(22): [12],
    .cameraDevices: [31],
  ]
  var flags: [PrivacyProperty: Bool] = [
    .processRunningInput(21): false,
    .processRunningInput(22): false,
    .cameraRunning(31): false,
  ]
  var observers: [PrivacyProperty: @MainActor @Sendable () -> Void] = [:]
  var installations: [PrivacyProperty: Int] = [:]
  var failures = Set<PrivacyProperty>()

  func objects(_ property: PrivacyProperty) -> [UInt32]? { objects[property] }

  func flag(_ property: PrivacyProperty) -> Bool? { flags[property] }

  func observe(_ property: PrivacyProperty, changed: @escaping @MainActor @Sendable () -> Void)
    -> (@MainActor () -> Void)?
  {
    guard !failures.contains(property) else { return nil }

    installations[property, default: 0] += 1
    observers[property] = changed

    return { self.observers[property] = nil }
  }

  func emit(_ property: PrivacyProperty) {
    observers[property]?()
  }
}
