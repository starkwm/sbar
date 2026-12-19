import AppKit
import Foundation
import Testing

@testable import SbarCore

@Suite("KeepAwakeProvider")
@MainActor
struct KeepAwakeProviderTests {
  @Test("perform: start, stop, and toggle hold exactly one assertion at a time")
  func controls() throws {
    let assertions = TestAssertions()
    let provider = KeepAwakeProvider(assertions: assertions, sleep: hang, notifications: .init())
    defer { provider.stop() }
    var state = KeepAwakeState()
    provider.configure(.init()) { state = $0 }

    #expect(throws: Never.self) { try provider.perform(.init(operation: .stop)) }
    #expect(assertions.held.isEmpty)

    try provider.perform(.init(operation: .start))
    try provider.perform(.init(operation: .start))

    #expect(state.active)
    #expect(state.expiresAt == nil)
    #expect(assertions.held.count == 1)
    #expect(assertions.created == [false, false])

    try provider.perform(.init(operation: .toggle))

    #expect(!state.active)
    #expect(assertions.held.isEmpty)

    try provider.perform(.init(operation: .toggle))

    #expect(state.active)
    #expect(try provider.perform(.init(operation: .status)).active)
  }

  @Test("perform: requires an active item and reports assertion failures")
  func failures() throws {
    let assertions = TestAssertions()
    let provider = KeepAwakeProvider(assertions: assertions, sleep: hang, notifications: .init())
    defer { provider.stop() }

    #expect(throws: (any Error).self) { try provider.perform(.init(operation: .start)) }

    provider.configure(.init()) { _ in }
    assertions.fails = true

    #expect(throws: (any Error).self) { try provider.perform(.init(operation: .start)) }
    #expect(!provider.state.active)
  }

  @Test("perform: timed sessions publish each minute change and release at the deadline")
  func timer() async throws {
    var now = Date(timeIntervalSince1970: 0)
    var delays: [Duration] = []
    let assertions = TestAssertions()
    let provider = KeepAwakeProvider(
      assertions: assertions,
      now: { now },
      sleep: { delay in
        delays.append(delay)
        now += Double(delay.components.seconds)
      },
      notifications: .init()
    )
    defer { provider.stop() }
    var labels: [String] = []
    provider.configure(.init(duration: 3600)) { labels.append($0.remaining) }

    try provider.perform(.init(operation: .start, duration: 90))
    try await waitUntil { !provider.state.active }

    #expect(delays == [.seconds(30), .seconds(60)])
    #expect(labels.suffix(3) == ["2m", "1m", ""])
    #expect(assertions.held.isEmpty)

    try provider.perform(.init(operation: .toggle))

    #expect(provider.state.remainingSeconds == 3600)

    try provider.perform(.init(operation: .start))

    #expect(provider.state.active)
    #expect(provider.state.expiresAt == nil)
  }

  @Test("didWake: a session that expired during sleep ends on wake")
  func wake() throws {
    var now = Date(timeIntervalSince1970: 0)
    let center = NotificationCenter()
    let assertions = TestAssertions()
    let provider = KeepAwakeProvider(
      assertions: assertions,
      now: { now },
      sleep: hang,
      notifications: center
    )
    defer { provider.stop() }
    var state = KeepAwakeState()
    provider.configure(.init()) { state = $0 }
    try provider.perform(.init(operation: .start, duration: 900))
    now += 600
    center.post(name: NSWorkspace.didWakeNotification, object: nil)

    #expect(state.remainingSeconds == 300)

    now += 600
    center.post(name: NSWorkspace.didWakeNotification, object: nil)

    #expect(!state.active)
    #expect(assertions.held.isEmpty)
  }

  @Test("configure: reloads keep the session and a display change replaces the assertion")
  func reload() throws {
    let assertions = TestAssertions()
    let provider = KeepAwakeProvider(assertions: assertions, sleep: hang, notifications: .init())
    defer { provider.stop() }
    var state = KeepAwakeState()
    provider.configure(.init()) { state = $0 }
    try provider.perform(.init(operation: .start, duration: 600))
    provider.configure(.init()) { state = $0 }

    #expect(state.active)
    #expect(assertions.created == [false])

    provider.configure(.init(display: true)) { state = $0 }

    #expect(state.display)
    #expect(state.remainingSeconds == 600)
    #expect(assertions.created == [false, true])
    #expect(assertions.held.count == 1)

    provider.stop()

    #expect(assertions.held.isEmpty)
    #expect(throws: (any Error).self) { try provider.perform(.init(operation: .status)) }
  }

  @Test("ProviderRuntime.configure: removing the last item releases the assertion")
  func runtime() throws {
    let assertions = TestAssertions()
    let runtime = ProviderRuntime(
      keepAwake: KeepAwakeProvider(assertions: assertions, sleep: hang, notifications: .init())
    )
    defer { runtime.stop() }
    let item = Item(id: "awake", type: .keepAwake)
    runtime.configure(Configuration(bar: .init(), items: .init(right: [item])))

    let actions = ActionRunner()
    actions.keepAwakeAction = { _ = try runtime.controlKeepAwake($0) }
    actions.run(ItemAction(kind: .keepAwake, value: "start:1h"))

    #expect(actions.errorMessage == nil)
    #expect(runtime.presentation(for: item)?.text == "1h")
    #expect(runtime.sharedValues[.keepAwake] == "Awake 1h")

    runtime.configure(Configuration(bar: .init(), items: .init()))

    #expect(assertions.held.isEmpty)
    #expect(throws: (any Error).self) { try runtime.controlKeepAwake(.init(operation: .start)) }
  }

  @Test("ControlRouter.handle: controls keep awake with optional durations")
  func router() throws {
    let assertions = TestAssertions()
    let runtime = ProviderRuntime(
      keepAwake: KeepAwakeProvider(assertions: assertions, sleep: hang, notifications: .init())
    )
    defer { runtime.stop() }
    runtime.configure(
      Configuration(bar: .init(), items: .init(right: [Item(id: "awake", type: .keepAwake)]))
    )
    let router = ControlRouter(
      store: ConfigurationStore(
        configurationURL: URL(fileURLWithPath: "/tmp/not-created-\(UUID().uuidString).json")
      ),
      providers: runtime,
      events: EventBus(),
      actions: ActionRunner()
    )
    let started = router.handle(
      ControlRequest(command: "keepAwake", arguments: ["start"], value: .string("30m"))
    )
    guard case .object(let value) = started.value else {
      Issue.record("Expected a keep awake snapshot")

      return
    }

    #expect(value["active"] == .bool(true))
    #expect(value["remainingSeconds"] == .number(1800))

    for request in [
      ControlRequest(command: "keepAwake", arguments: ["start"], value: .string("forever")),
      ControlRequest(command: "keepAwake", arguments: ["stop"], value: .string("1h")),
      ControlRequest(command: "keepAwake", arguments: ["pause"]),
    ] {
      #expect(!router.handle(request).ok)
    }

    #expect(router.handle(ControlRequest(command: "keepAwake", arguments: ["stop"])).ok)
    #expect(assertions.held.isEmpty)
  }
}

private let hang: @MainActor (Duration) async throws -> Void = { _ in
  try await Task.sleep(for: .seconds(3600))
}

@MainActor
private final class TestAssertions: KeepAwakeAssertions {
  var created: [Bool] = []
  var held = Set<UInt32>()
  var fails = false
  private var next: UInt32 = 1

  func create(display: Bool) -> UInt32? {
    guard !fails else { return nil }

    created.append(display)
    next += 1
    held.insert(next)

    return next
  }

  func release(_ assertion: UInt32) {
    held.remove(assertion)
  }
}
