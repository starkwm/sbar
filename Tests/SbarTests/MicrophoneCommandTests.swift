import ArgumentParser
import Testing

@testable import Sbar

@Suite("MicrophoneCommand")
struct MicrophoneCommandTests {
  @Test(
    "parseAsRoot: accepts operations and socket overrides",
    arguments: ["status", "mute", "unmute", "toggle"]
  )
  func operations(operation: String) throws {
    let command = try #require(
      SbarCommand.parseAsRoot(["microphone", operation, "--socket", "/tmp/mic.sock"])
        as? MicrophoneCommand
    )

    #expect(command.operation.rawValue == operation)
    #expect(command.options.socket == "/tmp/mic.sock")
  }

  @Test("parseAsRoot: rejects missing and unknown operations")
  func invalid() {
    for args in [["microphone"], ["microphone", "silence"]] {
      #expect(throws: (any Error).self) { try SbarCommand.parseAsRoot(args) }
    }
  }
}
