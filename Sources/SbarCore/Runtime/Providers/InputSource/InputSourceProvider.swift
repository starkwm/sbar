import Carbon
import Foundation

/// Follows the selected keyboard input source through Text Input Sources notifications and selects
/// the next or previous enabled source for native actions.
@MainActor
final class InputSourceProvider {
  private let access: any InputSourceAccess
  private var cancel: (@MainActor () -> Void)?
  private var update: (@MainActor (InputSourceState) -> Void)?
  private var generation = UUID()

  init(access: any InputSourceAccess = SystemInputSourceAccess()) {
    self.access = access
  }

  func start(update: @escaping @MainActor (InputSourceState) -> Void) {
    stop()
    self.update = update
    let generation = generation
    cancel = access.observe { [weak self] in
      guard let self, self.generation == generation else { return }

      self.refresh()
    }
    refresh()
  }

  func stop() {
    generation = UUID()
    cancel?()
    cancel = nil
    update = nil
  }

  /// Selects the neighbouring enabled source, wrapping at either end. Works without an active item.
  func perform(_ operation: InputSourceOperation) throws {
    let sources = access.sources() ?? []
    guard !sources.isEmpty else { throw MessageError.message("No enabled input sources.") }

    let current = access.current()?.id
    let target: Int

    if let index = sources.firstIndex(where: { $0.id == current }) {
      target = (index + (operation == .next ? 1 : sources.count - 1)) % sources.count
    } else {
      target = 0
    }

    guard access.select(sources[target].id) else {
      throw MessageError.message("Could not select \(sources[target].name).")
    }

    refresh()
  }

  private func refresh() {
    update?(InputSourceState(current: access.current(), sources: access.sources() ?? []))
  }
}

@MainActor
protocol InputSourceAccess {
  func current() -> InputSource?
  /// Enabled keyboard sources that can be selected, in the order macOS lists them.
  func sources() -> [InputSource]?
  func select(_ id: String) -> Bool
  func observe(_ changed: @escaping @MainActor () -> Void) -> @MainActor () -> Void
}

@MainActor
private final class SystemInputSourceAccess: InputSourceAccess {
  func current() -> InputSource? {
    TISCopyCurrentKeyboardInputSource().map { Self.source($0.takeRetainedValue()) } ?? nil
  }

  func sources() -> [InputSource]? {
    Self.list()?.compactMap(Self.source)
  }

  func select(_ id: String) -> Bool {
    guard let source = Self.list()?.first(where: { Self.source($0)?.id == id }) else {
      return false
    }

    return TISSelectInputSource(source) == noErr
  }

  func observe(_ changed: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
    let center = DistributedNotificationCenter.default()
    let tokens = [
      kTISNotifySelectedKeyboardInputSourceChanged, kTISNotifyEnabledKeyboardInputSourcesChanged,
    ].map { name in
      center.addObserver(forName: Notification.Name(name as String), object: nil, queue: .main) {
        _ in MainActor.assumeIsolated { changed() }
      }
    }

    return { for token in tokens { center.removeObserver(token) } }
  }

  private static func list() -> [TISInputSource]? {
    let filter =
      [
        kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
        kTISPropertyInputSourceIsSelectCapable as String: true,
      ] as CFDictionary

    return TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource]
  }

  private static func source(_ source: TISInputSource) -> InputSource? {
    guard let id: String = property(source, kTISPropertyInputSourceID) else { return nil }

    return InputSource(
      id: id,
      name: property(source, kTISPropertyLocalizedName) ?? id,
      languages: property(source, kTISPropertyInputSourceLanguages) ?? []
    )
  }

  private static func property<Value>(_ source: TISInputSource, _ key: CFString) -> Value? {
    guard let pointer = TISGetInputSourceProperty(source, key) else { return nil }

    return Unmanaged<AnyObject>.fromOpaque(pointer).takeUnretainedValue() as? Value
  }
}
