import Testing

@testable import SbarCore

@Suite("InputSourceProvider")
@MainActor
struct InputSourceProviderTests {
  @Test("start: publishes the selected source and follows change notifications")
  func changes() {
    let access = TestInputSourceAccess()
    let provider = InputSourceProvider(access: access)
    defer { provider.stop() }
    var state = InputSourceState()
    provider.start { state = $0 }

    #expect(state.current?.id == "us")
    #expect(state.sources.count == 3)

    access.selected = "fr"
    access.changed?()

    #expect(state.current?.id == "fr")
  }

  @Test(
    "perform: next and previous wrap around the enabled sources",
    arguments: [
      (InputSourceOperation.next, "us", "fr"), (.next, "ja", "us"), (.previous, "us", "ja"),
      (.previous, "fr", "us"), (.next, "removed", "us"),
    ]
  )
  func cycling(operation: InputSourceOperation, from: String, to: String) throws {
    let access = TestInputSourceAccess()
    access.selected = from
    let provider = InputSourceProvider(access: access)
    defer { provider.stop() }
    var state = InputSourceState()
    provider.start { state = $0 }

    try provider.perform(operation)

    #expect(access.selected == to)
    #expect(access.selections == [to])
    #expect(state.current?.id == to)
  }

  @Test("perform: reports missing sources and refused selections without an active item")
  func failures() {
    let access = TestInputSourceAccess()
    let provider = InputSourceProvider(access: access)
    access.refuses = true

    #expect(throws: (any Error).self) { try provider.perform(.next) }
    #expect(access.selected == "us")

    access.list = []

    #expect(throws: (any Error).self) { try provider.perform(.next) }
  }

  @Test("stop: removes observers and ignores callbacks from an earlier session")
  func lifecycle() {
    let access = TestInputSourceAccess()
    let provider = InputSourceProvider(access: access)
    var updates = 0
    provider.start { _ in updates += 1 }
    let stale = access.changed
    provider.start { _ in updates += 1 }

    #expect(access.observers == 1)

    stale?()

    #expect(updates == 2)

    provider.stop()
    stale?()

    #expect(access.observers == 0)
    #expect(updates == 2)
  }

  @Test("ActionRunner.run: native actions cycle sources through the runtime")
  func actions() async throws {
    let access = TestInputSourceAccess()
    let runtime = ProviderRuntime(inputSource: InputSourceProvider(access: access))
    defer { runtime.stop() }
    let item = Item(id: "input", type: .inputSource)
    runtime.configure(
      Configuration(bar: .init(), items: .init(right: [item, item.with(id: "copy")]))
    )

    #expect(access.observers == 1)
    #expect(runtime.presentation(for: item)?.text == "EN")

    let actions = ActionRunner()
    actions.inputSourceAction = { try runtime.controlInputSource($0) }
    actions.run(ItemAction(kind: .inputSource, value: "next"))

    #expect(actions.errorMessage == nil)
    #expect(runtime.presentation(for: item)?.text == "FR")

    actions.run(ItemAction(kind: .inputSource, value: "sideways"))

    #expect(actions.errorMessage == "action.value: Expected next or previous.")

    runtime.configure(Configuration(bar: .init(), items: .init()))

    #expect(access.observers == 0)
  }
}

extension Item {
  fileprivate func with(id: String) -> Item {
    var item = self
    item.id = id

    return item
  }
}

@MainActor
private final class TestInputSourceAccess: InputSourceAccess {
  var list: [InputSource]? = [
    .init(id: "us", name: "U.S.", languages: ["en"]),
    .init(id: "fr", name: "French", languages: ["fr"]),
    .init(id: "ja", name: "Hiragana", languages: ["ja"]),
  ]
  var selected = "us"
  var selections: [String] = []
  var refuses = false
  var changed: (@MainActor () -> Void)?
  var observers = 0

  func current() -> InputSource? { list?.first { $0.id == selected } }

  func sources() -> [InputSource]? { list }

  func select(_ id: String) -> Bool {
    guard !refuses else { return false }

    selections.append(id)
    selected = id

    return true
  }

  func observe(_ changed: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
    observers += 1
    self.changed = changed

    return { self.observers -= 1 }
  }
}
