import ArgumentParser
import SbarCore

struct KeepAwakeCommand: ParsableCommand {
  enum Operation: String, ExpressibleByArgument, CaseIterable {
    case status, start, stop, toggle
  }

  static let configuration = CommandConfiguration(
    commandName: "keep-awake",
    abstract: "Inspect or control keep awake."
  )

  @OptionGroup var options: SocketOptions
  @Argument(help: "Operation: status, start, stop, or toggle.")
  var operation: Operation
  @Option(help: "How long to stay awake when starting, such as 15m, 1h, or 1h30m.")
  var duration: String?

  mutating func validate() throws {
    if duration != nil, operation != .start, operation != .toggle {
      throw ValidationError("--duration applies only to start and toggle.")
    }
  }

  mutating func run() throws {
    try options.send(
      ControlRequest(
        command: "keepAwake",
        arguments: [operation.rawValue],
        value: duration.map(JSONValue.string)
      )
    )
  }
}
