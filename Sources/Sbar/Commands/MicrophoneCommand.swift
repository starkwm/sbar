import ArgumentParser
import SbarCore

struct MicrophoneCommand: ParsableCommand {
  enum Operation: String, ExpressibleByArgument, CaseIterable {
    case status, mute, unmute, toggle
  }

  static let configuration = CommandConfiguration(
    commandName: "microphone",
    abstract: "Inspect, mute, or unmute the default input device."
  )

  @OptionGroup var options: SocketOptions
  @Argument(help: "Operation: status, mute, unmute, or toggle.")
  var operation: Operation

  mutating func run() throws {
    try options.send(ControlRequest(command: "microphone", arguments: [operation.rawValue]))
  }
}
