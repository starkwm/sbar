import ArgumentParser
import Testing

@testable import Sbar

@Suite("KeepAwakeCommand")
struct KeepAwakeCommandTests {
  @Test(
    "parseAsRoot: accepts operations and socket overrides",
    arguments: ["status", "start", "stop", "toggle"]
  )
  func operations(operation: String) throws {
    let command = try #require(
      SbarCommand.parseAsRoot(["keep-awake", operation, "--socket", "/tmp/awake.sock"])
        as? KeepAwakeCommand
    )

    #expect(command.operation.rawValue == operation)
    #expect(command.options.socket == "/tmp/awake.sock")
  }

  @Test("parseAsRoot: accepts durations only for start and toggle")
  func durations() throws {
    let command = try #require(
      SbarCommand.parseAsRoot(["keep-awake", "start", "--duration", "1h30m"]) as? KeepAwakeCommand
    )

    #expect(command.duration == "1h30m")

    for args in [
      ["keep-awake"], ["keep-awake", "pause"], ["keep-awake", "stop", "--duration", "1h"],
      ["keep-awake", "status", "--duration", "1h"],
    ] {
      #expect(throws: (any Error).self) { try SbarCommand.parseAsRoot(args) }
    }
  }
}
