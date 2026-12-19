import Foundation

extension WidgetState {
  func textEntries(for item: Item) -> [[String: String]] {
    switch self {
    case .vpn(let state):
      guard state.available else { return [] }

      return state.services.sorted {
        $0.name == $1.name ? $0.id < $1.id : $0.name < $1.name
      }.enumerated().map { index, service in
        let cleaned = service.name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let name = cleaned.isEmpty ? "VPN" : cleaned

        return [
          "name": name, "serviceId": service.id, "status": service.status.rawValue,
          "connected": String(service.status == .connected),
          "available": String(service.status != .unavailable),
          "index": String(index + 1), "value": "\(name) \(service.status.label)",
        ]
      }
    case .bluetooth(let state):
      guard state.status == .connected else { return [] }

      return state.devices.sorted {
        $0.name == $1.name ? $0.id < $1.id : $0.name < $1.name
      }.enumerated().map { index, device in
        let cleaned = device.name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let name = cleaned.isEmpty ? "Unnamed device" : cleaned

        return [
          "name": name, "deviceId": device.id, "status": "connected", "connected": "true",
          "index": String(index + 1), "value": "\(name) connected",
          "battery": device.battery.map(String.init) ?? "",
          "lowBattery": String(device.isLow(threshold: state.threshold(for: item))),
        ]
      }
    default: return []
    }
  }

  func textValues(for item: Item) -> [String: String] {
    switch self {
    case .agentActivity(let state):
      return state.selected(item.agentActivity ?? AgentActivityConfiguration()).values()
    case .cpu(let state):
      let percentage = state.percentage(smoothingSamples: item.cpu?.smoothingSamples ?? 1)

      return [
        "percentage": percentage.map(String.init) ?? "", "available": String(percentage != nil),
      ]
    case .battery(let percentage, let charging, let pluggedIn):
      return [
        "percentage": percentage.map(String.init) ?? "", "charging": String(charging),
        "pluggedIn": String(pluggedIn), "available": String(percentage != nil),
        "status": percentage == nil
          ? "noBattery" : charging ? "charging" : pluggedIn ? "pluggedIn" : "onBattery",
      ]
    case .volume(let percentage, let muted, let available):
      return [
        "percentage": percentage.map(String.init) ?? "", "muted": String(muted),
        "available": String(available),
        "status": !available
          ? "unavailable" : muted ? "muted" : percentage == nil ? "fixed" : "available",
      ]
    case .memory(let state):
      guard state.available, let used = state.usedBytes, let total = state.totalBytes else {
        return ["available": "false"]
      }

      return [
        "available": "true", "used": state.value(format: .used),
        "total": ByteCountFormatter.string(fromByteCount: Int64(total), countStyle: .memory),
        "percentage": String(Int((Double(used) / Double(total) * 100).rounded())),
        "usedBytes": String(used), "totalBytes": String(total),
      ]
    case .disk(let state):
      guard state.available, let free = state.freeBytes, let total = state.totalBytes else {
        return ["available": "false"]
      }

      return [
        "available": "true", "used": state.value(format: .used), "free": state.value(format: .free),
        "total": state.value(format: .total), "freeBytes": String(free),
        "totalBytes": String(total),
        "percentage": String(Int((Double(total - free) / Double(total) * 100).rounded())),
      ]
    case .media(let state):
      let player = state.selected(source: item.media?.source)

      return [
        "available": String(player != nil && player?.status != .unknown),
        "title": player?.title ?? "", "artist": player?.artist ?? "",
        "source": player?.source.name ?? "",
        "status": player?.status.rawValue ?? "unknown",
        "playing": String(player?.status == .playing),
      ]
    case .weather(let state):
      return state.textValues(settings: item.weather)
    case .reminders(let state):
      return state.textValues(settings: item.reminders)
    case .pomodoro(let state):
      return state.textValues
    case .mail(let state):
      return [
        "unreadCount": state.status == .available ? state.unreadCount.map(String.init) ?? "" : "",
        "status": state.status.rawValue, "available": String(state.status == .available),
      ]
    case .network(let connection):
      let selected =
        item.network?.interface.map { $0 == connection ? connection : .offline } ?? connection

      return ["status": selected.rawValue, "connected": String(selected != .offline)]
    case .vpn(let state):
      let names = state.services.filter { $0.status != .disconnected }.map(\.name).sorted()

      return [
        "status": state.status.rawValue, "names": names.joined(separator: ", "),
        "connected": String(state.status == .connected), "available": String(state.available),
      ]
    case .bluetooth(let state):
      return [
        "status": state.status.rawValue,
        "names": state.devices.map(\.name).sorted().joined(separator: ", "),
        "count": String(state.devices.count), "connected": String(state.status == .connected),
        "lowestBattery": state.lowest.flatMap(\.battery).map(String.init) ?? "",
        "lowestBatteryName": state.lowest?.name ?? "",
      ]
    case .audioDevice(let state):
      let endpoint = item.audioDevice?.device == .input ? state.input : state.output

      return [
        "name": endpoint.name ?? "", "status": endpoint.status.rawValue,
        "available": String(endpoint.status == .available),
      ]
    case .privacy(let state):
      return state.textValues(for: item)
    case .inputSource(let state):
      return state.textValues
    case .keepAwake(let state):
      return state.textValues
    case .thermal(let state):
      return state.textValues
    case .microphone(let state):
      return state.textValues
    case .spaces, .aerospace, .yabai, .throughput, .calendar:
      return [:]
    }
  }
}
