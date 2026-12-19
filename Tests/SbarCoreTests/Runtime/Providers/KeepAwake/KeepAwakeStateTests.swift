import AppKit
import Foundation
import Testing

@testable import SbarCore

@Suite("KeepAwakeState")
struct KeepAwakeStateTests {
  private let now = Date(timeIntervalSince1970: 1_000_000)

  @Test(
    "presentation(for:): shows the remaining time for timed sessions and only a symbol otherwise"
  )
  func presentation() {
    let item = Item(id: "awake", type: .keepAwake)
    let timed = KeepAwakeState(active: true, expiresAt: now.addingTimeInterval(3900), now: now)
    let indefinite = KeepAwakeState(active: true, now: now)
    let off = KeepAwakeState(now: now)

    #expect(timed.presentation(for: item).text == "1h 5m")
    #expect(timed.presentation(for: item).symbol == "cup.and.saucer.fill")
    #expect(
      timed.presentation(for: item).accessibilityLabel == "Keeping the Mac awake, 1h 5m left"
    )
    #expect(timed.text == "Awake 1h 5m")
    #expect(indefinite.presentation(for: item).text == "")
    #expect(
      indefinite.presentation(for: item).accessibilityLabel
        == "Keeping the Mac awake until turned off"
    )
    #expect(indefinite.text == "Awake")
    #expect(off.presentation(for: item).symbol == "cup.and.saucer")
    #expect(off.presentation(for: item).accessibilityLabel == "Keep awake off")
    #expect(off.text == "Off")

    for status in KeepAwakeStatus.allCases {
      guard case .system(let name) = status.defaultSymbol else { continue }

      #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
    }
  }

  @Test("presentation(for:): configured symbols, tints, and hiding apply by status")
  func overrides() {
    let item = Item(
      id: "awake",
      type: .keepAwake,
      keepAwake: .init(
        symbols: .init(on: .system("bolt.fill"), off: .system("bolt")),
        tints: ["on": "#A3BE8C"],
        hideWhenOff: true
      )
    )
    let on = KeepAwakeState(active: true, now: now).presentation(for: item)
    let off = KeepAwakeState(now: now).presentation(for: item)

    #expect(on.symbol == "bolt.fill")
    #expect(on.tint == "#A3BE8C")
    #expect(!on.hidden)
    #expect(off.symbol == "bolt")
    #expect(off.tint == nil)
    #expect(off.hidden)
  }

  @Test("jsonValue: reports the session for the CLI")
  func json() {
    let state = KeepAwakeState(
      active: true,
      display: true,
      expiresAt: now.addingTimeInterval(90),
      now: now
    )

    #expect(
      state.jsonValue()
        == .object([
          "status": .string("on"), "active": .bool(true), "display": .bool(true),
          "remainingSeconds": .number(90),
          "expiresAt": .string(now.addingTimeInterval(90).ISO8601Format()),
        ])
    )
    guard case .object(let off) = KeepAwakeState(now: now).jsonValue() else {
      Issue.record("Expected an object")

      return
    }

    #expect(off["remainingSeconds"] == .null)
    #expect(off["expiresAt"] == .null)
  }

  @MainActor
  @Test("ProviderRuntime.presentation(for:): templates expose the session fields")
  func templates() {
    let runtime = ProviderRuntime()
    runtime.updateWidgetState(
      .keepAwake(.init(active: true, expiresAt: now.addingTimeInterval(1500), now: now)),
      for: .keepAwake
    )
    let item = Item(
      id: "awake",
      type: .keepAwake,
      text: "{{#active}}☕ {{remaining}}{{/active}}{{#indefinite}} ∞{{/indefinite}} {{status}}"
    )

    #expect(runtime.presentation(for: item)?.text == "☕ 25m on")
  }
}
