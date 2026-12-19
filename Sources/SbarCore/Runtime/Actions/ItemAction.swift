import Foundation

struct ItemAction: Codable, Equatable, Sendable {
  enum Kind: String, Codable, CaseIterable, Sendable {
    case command, url, application, pomodoro, inputSource, keepAwake, microphone
  }

  var kind: Kind
  var value: String

  func validate(path: String) throws {
    if kind == .pomodoro, PomodoroOperation(rawValue: value) == nil || value == "status" {
      throw ConfigurationError.invalidValue(
        path: "\(path).value",
        reason: "Expected start, pause, resume, toggle, reset, or skip."
      )
    }
    if kind == .inputSource, InputSourceOperation(rawValue: value) == nil {
      throw ConfigurationError.invalidValue(
        path: "\(path).value",
        reason: "Expected next or previous."
      )
    }
    if kind == .microphone, MicrophoneOperation(rawValue: value) == nil {
      throw ConfigurationError.invalidValue(
        path: "\(path).value",
        reason: "Expected mute, unmute, or toggle."
      )
    }
    if kind == .keepAwake, KeepAwakeRequest(action: value) == nil {
      throw ConfigurationError.invalidValue(
        path: "\(path).value",
        reason: "Expected start, stop, toggle, or start: with a duration such as start:1h."
      )
    }
  }
}
