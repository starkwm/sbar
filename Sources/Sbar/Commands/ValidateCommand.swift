import ArgumentParser
import SbarCore

struct ValidateCommand: ParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "validate",
    abstract: "Validate a configuration file without starting the bar."
  )

  @OptionGroup var options: ConfigurationOptions

  mutating func run() throws {
    try ConfigurationValidator.validate(url: options.configurationURL)

    print("Configuration is valid.")
  }
}
