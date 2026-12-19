import SwiftUI

struct InteractiveItemView: View {
  let item: Item
  let defaultStyle: ItemStyle?
  var tracksHitRegion = true

  var body: some View {
    if providers.isVisible(item, displayUUID: barDisplayUUID) {
      content
    }
  }

  @Environment(\.barPosition) private var barPosition
  @Environment(\.barDisplayUUID) private var barDisplayUUID

  @Environment(ProviderRuntime.self) private var providers

  @Environment(ActionRunner.self) private var actions

  @State private var hovering = false
  @State private var showingPopup = false

  private var style: ItemStyle {
    var style = (item.style ?? ItemStyle()).resolved(over: defaultStyle)

    if let tint = providers.presentation(for: item, displayUUID: barDisplayUUID)?.tint {
      style.tint = tint
    }

    return style
  }

  private var itemView: some View {
    BarItemView(
      configuration: item,
      symbolFontSize: style.fontSize ?? 13,
      symbolFontWeight: style.symbolFontWeight,
      tintOverride: hovering && interactive ? style.hoverTint : nil
    )
  }

  private var content: some View {
    Group {
      if item.type == .group {
        let layout = barPosition.stack(spacing: item.itemSpacing ?? 4)
        layout {
          ForEach(visibleChildren) { child in
            AnyView(
              InteractiveItemView(
                item: child,
                defaultStyle: item.childStyle?.resolved(over: defaultStyle) ?? defaultStyle,
                tracksHitRegion: tracksHitRegion
              )
            )
          }
        }
      } else if item.primaryAction != nil || hasPopup || hasNativeControls {
        Button {
          if let action = item.primaryAction ?? defaultAction {
            actions.run(action)
          }
          if hasPopup { showingPopup.toggle() }
        } label: {
          itemView
        }
        .buttonStyle(ItemButtonStyle())
      } else {
        itemView
      }
    }
    .modifier(ItemStyleModifier(style: style, hovering: hovering && interactive))
    .modifier(HitRegionModifier(enabled: tracksHitRegion))
    .contentShape(Rectangle())
    .onHover { hovering = $0 }
    .contextMenu {
      if item.type == .pomodoro {
        Button("Start") { runPomodoro(.start) }.disabled(providers.pomodoroState?.status != .ready)
        Button("Pause") { runPomodoro(.pause) }.disabled(
          providers.pomodoroState?.status != .running
        )
        Button("Resume") { runPomodoro(.resume) }.disabled(
          providers.pomodoroState?.status != .paused
        )
        Button("Skip phase") { runPomodoro(.skip) }
        Button("Reset cycle") { runPomodoro(.reset) }
      }
      if item.type == .keepAwake {
        Button("Keep awake") { actions.run(ItemAction(kind: .keepAwake, value: "start")) }
        Button("Keep awake for 1 hour") {
          actions.run(ItemAction(kind: .keepAwake, value: "start:1h"))
        }
        Button("Allow sleep") { actions.run(ItemAction(kind: .keepAwake, value: "stop")) }
      }
      if item.type == .microphone {
        Button("Mute microphone") { actions.run(ItemAction(kind: .microphone, value: "mute")) }
        Button("Unmute microphone") {
          actions.run(ItemAction(kind: .microphone, value: "unmute"))
        }
      }
      if item.type == .inputSource {
        Button("Next input source") { actions.run(ItemAction(kind: .inputSource, value: "next")) }
        Button("Previous input source") {
          actions.run(ItemAction(kind: .inputSource, value: "previous"))
        }
      }
      if let action = item.secondaryAction {
        Button("Run secondary action") { actions.run(action) }
      }
    }
    .popover(isPresented: $showingPopup, arrowEdge: barPosition.popoverEdge) {
      VStack(alignment: .leading, spacing: 8) {
        if item.type == .agentActivity { AgentActivityPopup(item: item) }
        if let popup = item.popup { Text(popup).textSelection(.enabled) }

        ForEach(visibleChildren) { child in
          AnyView(
            InteractiveItemView(
              item: child,
              defaultStyle: defaultStyle,
              tracksHitRegion: tracksHitRegion
            )
          )
        }

        if let error = actions.errorMessage { Text(error).foregroundStyle(.red) }
      }
      .padding()
      .frame(minWidth: 120, maxWidth: 480)
      .focusEffectDisabled()
      .environment(\.barPosition, .top)
    }
    .help(
      providers.presentation(for: item, displayUUID: barDisplayUUID)?.accessibilityLabel ?? item.id
    )
  }

  private var visibleChildren: [Item] {
    (item.children ?? []).filter { providers.isVisible($0, displayUUID: barDisplayUUID) }
  }

  private var interactive: Bool {
    item.primaryAction != nil || item.secondaryAction != nil || hasPopup || hasNativeControls
  }

  /// Items whose provider has built-in click and context-menu controls.
  private var hasNativeControls: Bool {
    [.pomodoro, .inputSource, .keepAwake, .microphone].contains(item.type)
  }

  /// The click action for native controls without a configured primary action or popup.
  private var defaultAction: ItemAction? {
    guard item.popup == nil else { return nil }

    switch item.type {
    case .pomodoro: return ItemAction(kind: .pomodoro, value: "toggle")
    case .inputSource: return ItemAction(kind: .inputSource, value: "next")
    case .keepAwake: return ItemAction(kind: .keepAwake, value: "toggle")
    case .microphone: return ItemAction(kind: .microphone, value: "toggle")
    default: return nil
    }
  }

  private var hasPopup: Bool {
    item.popup != nil || item.type == .popup || item.type == .agentActivity
  }

  private func runPomodoro(_ operation: PomodoroOperation) {
    actions.run(ItemAction(kind: .pomodoro, value: operation.rawValue))
  }
}

private struct ItemButtonStyle: ButtonStyle {
  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
  }
}
