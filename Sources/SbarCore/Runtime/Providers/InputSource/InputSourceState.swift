import Foundation

struct InputSourceState: Equatable, Sendable {
  var current: InputSource?
  var sources: [InputSource] = []

  var status: InputSourceStatus { current == nil ? .unavailable : .available }

  var text: String { current?.abbreviation ?? "Unavailable" }

  func presentation(for item: Item) -> WidgetPresentation {
    let settings = item.inputSource ?? InputSourceConfiguration()

    return WidgetPresentation(
      text: text,
      symbol: settings.showSymbol == false
        ? nil
        : item.symbol ?? settings.symbols?.resolve(status) ?? status.defaultSymbol,
      tint: settings.tints?[status.rawValue],
      hidden: current != nil && sources.count <= 1 && settings.hideWhenSingle == true,
      accessibilityLabel: current.map { "Input source: \($0.name)" } ?? "Input source unavailable"
    )
  }

  var textValues: [String: String] {
    [
      "name": current?.name ?? "", "id": current?.id ?? "",
      "language": current?.abbreviation ?? "", "count": String(sources.count),
      "status": status.rawValue, "available": String(current != nil),
    ]
  }
}

struct InputSource: Equatable, Sendable {
  var id: String
  var name: String
  var languages: [String] = []

  /// The primary language in capitals, such as `EN` or `ZH`, or the name when it has none.
  var abbreviation: String {
    guard let language = languages.first?.split(whereSeparator: { $0 == "-" || $0 == "_" }).first,
      !language.isEmpty
    else {
      return name
    }

    return language.uppercased()
  }
}

enum InputSourceStatus: String, Codable, CaseIterable, Sendable {
  case available, unavailable

  var defaultSymbol: ItemSymbol { self == .available ? "keyboard" : "exclamationmark.triangle" }
}
