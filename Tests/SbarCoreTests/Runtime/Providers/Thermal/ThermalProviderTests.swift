import Testing

@testable import SbarCore

@Suite("ThermalProvider")
@MainActor
struct ThermalProviderTests {
  @Test("start: publishes the current state and follows change notifications")
  func changes() {
    let access = TestThermalAccess()
    let provider = ThermalProvider(access: access)
    defer { provider.stop() }
    var state = ThermalState()
    provider.start { state = $0 }

    #expect(state == ThermalState(status: .fair))

    access.state = ThermalState(status: .fair, lowPower: true)
    access.changed?()

    #expect(state.lowPower)
  }

  @Test("stop: removes observers and ignores callbacks from an earlier session")
  func lifecycle() {
    let access = TestThermalAccess()
    let provider = ThermalProvider(access: access)
    var updates = 0
    provider.start { _ in updates += 1 }
    let stale = access.changed
    provider.start { _ in updates += 1 }

    #expect(access.observers == 1)

    stale?()

    #expect(updates == 2)

    provider.stop()
    access.changed?()

    #expect(access.observers == 0)
    #expect(updates == 2)
  }

  @Test("configure: shares one observer across items and stops with the last item")
  func runtime() {
    let access = TestThermalAccess()
    let runtime = ProviderRuntime(thermal: ThermalProvider(access: access))
    defer { runtime.stop() }
    let item = Item(id: "thermal", type: .thermal)
    var copy = item
    copy.id = "copy"
    runtime.configure(Configuration(bar: .init(), items: .init(right: [item, copy])))

    #expect(access.observers == 1)
    #expect(runtime.presentation(for: item)?.text == "Fair")

    access.state = ThermalState(status: .critical)
    access.changed?()

    #expect(runtime.presentation(for: copy)?.text == "Critical")

    runtime.configure(Configuration(bar: .init(), items: .init()))

    #expect(access.observers == 0)
  }
}

@MainActor
private final class TestThermalAccess: ThermalAccess {
  var state = ThermalState(status: .fair)
  var changed: (@MainActor () -> Void)?
  var observers = 0

  func read() -> ThermalState { state }

  func observe(_ changed: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
    observers += 1
    self.changed = changed

    return { self.observers -= 1 }
  }
}
