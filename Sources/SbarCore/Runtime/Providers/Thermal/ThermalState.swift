import Foundation

struct ThermalState: Equatable, Sendable {
  var status: ThermalStatus = .nominal
  var lowPower = false

  /// True while macOS reports serious or critical pressure and is likely limiting performance.
  var throttled: Bool { status == .serious || status == .critical }

  var text: String {
    switch (status, lowPower) {
    case (.nominal, true): "Low Power"
    case (_, true): "\(status.label) · Low Power"
    case (_, false): status.label
    }
  }

  func presentation(for item: Item) -> WidgetPresentation {
    let settings = item.thermal ?? ThermalConfiguration()
    // Low Power Mode shows only while the thermal state is nominal; pressure takes precedence.
    let showsLowPower = lowPower && status == .nominal
    let symbol =
      showsLowPower
      ? settings.symbols?.resolveLowPower() ?? "leaf.fill"
      : settings.symbols?.resolve(status) ?? status.defaultSymbol
    let tint =
      showsLowPower
      ? settings.tints?["lowPower"] ?? "#FFD60A"
      : settings.tints?[status.rawValue] ?? status.defaultTint

    return WidgetPresentation(
      text: text,
      symbol: settings.showSymbol == false ? nil : item.symbol ?? symbol,
      tint: tint,
      hidden: status == .nominal && !lowPower && settings.hideWhenNominal != false,
      accessibilityLabel: "Thermal state: \(text)"
    )
  }

  var textValues: [String: String] {
    [
      "status": status.rawValue, "nominal": String(status == .nominal),
      "throttled": String(throttled), "lowPower": String(lowPower),
    ]
  }
}

enum ThermalStatus: String, Codable, CaseIterable, Sendable {
  case nominal, fair, serious, critical

  init(_ state: ProcessInfo.ThermalState) {
    switch state {
    case .nominal: self = .nominal
    case .fair: self = .fair
    case .serious: self = .serious
    case .critical: self = .critical
    @unknown default: self = .critical
    }
  }

  var label: String { rawValue.capitalized }

  var defaultSymbol: ItemSymbol {
    switch self {
    case .nominal: "thermometer.low"
    case .fair: "thermometer.medium"
    case .serious: "thermometer.high"
    case .critical: "flame.fill"
    }
  }

  var defaultTint: String? {
    switch self {
    case .nominal: nil
    case .fair: "#FFD60A"
    case .serious: "#FF9F0A"
    case .critical: "#FF453A"
    }
  }
}
