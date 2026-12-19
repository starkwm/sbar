import AppKit
import Observation

@MainActor @Observable
final class ActionRunner {
  static func expand(
    _ value: String,
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) -> String {
    var result = value

    if let pattern = try? NSRegularExpression(pattern: #"\$\{([A-Za-z_][A-Za-z_0-9]*)\}"#) {
      for match in pattern.matches(in: value, range: NSRange(value.startIndex..., in: value))
        .reversed()
      {
        guard let keyRange = Range(match.range(at: 1), in: value),
          let replacement = environment[String(value[keyRange])],
          let range = Range(match.range, in: result)
        else { continue }

        result.replaceSubrange(range, with: replacement)
      }
    }

    return (result as NSString).expandingTildeInPath
  }

  private(set) var errorMessage: String?
  @ObservationIgnored var pomodoroAction: ((PomodoroOperation) throws -> Void)?
  @ObservationIgnored var inputSourceAction: ((InputSourceOperation) throws -> Void)?
  @ObservationIgnored var keepAwakeAction: ((KeepAwakeRequest) throws -> Void)?
  @ObservationIgnored var microphoneAction: ((MicrophoneOperation) throws -> Void)?

  @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]

  func run(_ action: ItemAction) {
    switch action.kind {
    case .pomodoro:
      do {
        try action.validate(path: "action")
        guard let operation = PomodoroOperation(rawValue: action.value), let pomodoroAction else {
          throw MessageError.message("No active pomodoro item.")
        }
        try pomodoroAction(operation)
        errorMessage = nil
      } catch { errorMessage = error.localizedDescription }

    case .inputSource:
      do {
        try action.validate(path: "action")
        guard let operation = InputSourceOperation(rawValue: action.value), let inputSourceAction
        else { throw MessageError.message("Input source actions are unavailable.") }
        try inputSourceAction(operation)
        errorMessage = nil
      } catch { errorMessage = error.localizedDescription }

    case .microphone:
      do {
        try action.validate(path: "action")
        guard let operation = MicrophoneOperation(rawValue: action.value), let microphoneAction
        else { throw MessageError.message("Microphone actions are unavailable.") }
        try microphoneAction(operation)
        errorMessage = nil
      } catch { errorMessage = error.localizedDescription }

    case .keepAwake:
      do {
        try action.validate(path: "action")
        guard let request = KeepAwakeRequest(action: action.value), let keepAwakeAction else {
          throw MessageError.message("No active keepAwake item.")
        }
        try keepAwakeAction(request)
        errorMessage = nil
      } catch { errorMessage = error.localizedDescription }

    case .url:
      guard let url = URL(string: Self.expand(action.value)),
        ["https", "http", "mailto"].contains(url.scheme?.lowercased() ?? "")
      else {
        errorMessage = "Invalid URL action."

        return
      }

      errorMessage = NSWorkspace.shared.open(url) ? nil : "Could not open URL."

    case .application:
      let value = Self.expand(action.value)
      let url =
        value.hasPrefix("/")
        ? URL(fileURLWithPath: value)
        : NSWorkspace.shared.urlForApplication(withBundleIdentifier: value)
      guard let url else {
        errorMessage = "Application not found."

        return
      }

      NSWorkspace.shared.openApplication(at: url, configuration: .init()) { [weak self] _, error in
        let message = error?.localizedDescription
        Task { @MainActor [weak self] in self?.errorMessage = message }
      }

    case .command:
      let id = UUID()
      tasks[id] = Task { [weak self] in
        defer { self?.tasks[id] = nil }

        do {
          let result = try await ProcessRunner.run(
            executable: "/bin/sh",
            arguments: ["-c", action.value]
          )

          self?.errorMessage =
            result.exitCode == 0 ? nil : "Command exited \(result.exitCode): \(result.output)"
        } catch { self?.errorMessage = error.localizedDescription }
      }
    }
  }

  func stop() {
    for task in tasks.values { task.cancel() }

    tasks.removeAll()
  }
}
