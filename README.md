<p align="center">
    <img src="docs/sbar-banner.png" alt="sbar" width="600">
</p>

# sbar

Customisable status bar for macOS.

`sbar` is a configurable status bar with native system information, shell commands, and process plugins. Arrange items across the left, centre, and right of each display, and control the running bar from the command line.

## Requirements

- macOS 26 or later
- Apple silicon for Homebrew installs
- Swift 6.4 or later when building from source

## Quick start

```sh
brew tap starkwm/formulae
brew install starkwm/formulae/sbar
brew services start sbar
```

Without a configuration file, `sbar` shows the active application, a divider, and a clock. Create `~/.config/sbar/config.json` to choose your own items; changes reload automatically.

See [getting started](docs/getting-started.md) for source builds and setup, or the [configuration guide](docs/configuration.md) for a minimal config.

## Documentation

Read the docs on [stark.software/sbar](https://stark.software/sbar/) or browse the [documentation index](docs/index.md).

- [Getting started](docs/getting-started.md): requirements, installation, and source builds.
- [Configuration](docs/configuration.md): config files, bar settings, items, and refresh policies.
- [Providers](docs/index.md#providers): native system providers, shell commands, and plugins.
- [Themes and styling](docs/styling.md): colours, fonts, padding, and backgrounds.
- [Command line](docs/cli.md): start, validate, query, reload, update, trigger, subscribe, and stop.
- [Development](docs/development.md): build, test, and formatting commands.

## Examples

- [Everyday bar](examples/everyday/README.md): app shortcuts, system status popovers, and volume controls.
- [Vertical bar](examples/vertical/README.md): upright items on either side of the display.
- [Floating bar](examples/floating/README.md): inset edges and rounded corners.
- [Calendar bar](examples/calendar/README.md): upcoming events and state colours.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
