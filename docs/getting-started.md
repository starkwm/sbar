# Getting started

[Documentation index](index.md)

## Requirements

- macOS 26 or later
- Apple silicon for Homebrew installs
- Swift 6.4 or later and the macOS SDK when building from source

## Installation

### Homebrew

Install the latest release with [Homebrew](https://brew.sh):

```sh
brew tap starkwm/formulae
brew install starkwm/formulae/sbar
```

Start it now and at login:

```sh
brew services start sbar
```

### Build from source

```sh
git clone https://github.com/starkwm/sbar.git
cd sbar
make build
```

The development binary is written to `.build/debug/sbar`. Run it to start the bar:

```sh
.build/debug/sbar
```

Use `make release` for an optimised build in `.build/release`. The `sbar` executable is self-contained; copy it to a directory on your `PATH` to use the [CLI commands](cli.md).

A source build is not installed as a background service automatically. To run at login, create a Launch Agent that starts the executable using its absolute path.

## Configure the bar

Without a configuration file, `sbar` shows the active application, a divider, and a clock. Create `~/.config/sbar/config.json` to choose your own items. Changes reload automatically; invalid edits retain the last valid configuration.

Follow the [configuration guide](configuration.md) for a minimal example and validation, then choose your [providers](index.md#providers). The [Everyday bar](../examples/everyday/README.md) includes app shortcuts, system status popovers, and volume controls. The [floating bar](../examples/floating/README.md) uses inset edges and rounded corners.

Use `sbar stop` to stop the running bar. See the [CLI guide](cli.md) for custom configuration paths and control sockets.
