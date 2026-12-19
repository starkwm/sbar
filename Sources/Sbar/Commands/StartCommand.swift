import ArgumentParser
import SbarCore

struct StartCommand: ParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "start",
    abstract: "Start the status bar."
  )

  @OptionGroup var options: ConfigurationOptions

  mutating func run() {
    MainActor.assumeIsolated { SbarApp.run(configurationURL: options.configurationURL) }
  }
}
