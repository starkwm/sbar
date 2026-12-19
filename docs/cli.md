# Command line

[Documentation index](index.md)

## Show the version

```sh
sbar --version
```

Print the embedded version, such as `sbar version v0.0.0`, without starting the bar.

## Start the bar

Run `sbar` without a subcommand to start the bar. `sbar start` is the explicit equivalent:

```sh
sbar [start] [--config <path>]
```

Other invocations send commands to the running process. `validate` checks a configuration file independently. Commands return a nonzero exit status on failure. Run `sbar --help` or `sbar <command> --help` for help.

Client commands connect to `~/.config/sbar/control.sock`. An instance started with `--config` creates `control.sock` beside that file. Pass `--socket <path>` after the client subcommand to target it:

```sh
sbar start --config /path/to/config.json
# In another terminal:
sbar query --socket /path/to/control.sock
```

Only one instance can own a given socket, and clients must run as the same user.

## Validate configuration

```sh
sbar validate [--config <path>]
```

Check a configuration file without starting the bar. The default path is `~/.config/sbar/config.json`. Invalid or missing files produce an error and a nonzero exit status. Validation never writes the file. See [configuration](configuration.md) for the file format.

## Query state

```sh
sbar query [--diagnostics | --displays] [--socket <path>]
```

`query` returns the running configuration as JSON. `--diagnostics` returns the configuration path, current configuration error, last action error, and up to 100 recent runtime events. `--displays` returns connected display IDs, names, and whether each is primary. The two selectors are mutually exclusive.

## Reload configuration

```sh
sbar reload [--socket <path>]
```

Reload the file immediately. Invalid configuration returns an error and retains the last valid configuration.

## Update items

```sh
sbar set <item-id> <property> <value> [--socket <path>]
```

Values are parsed as JSON when possible, otherwise as strings. For example:

```sh
sbar set clock enabled false
sbar set clock style '{"tint":"#88C0D0"}'
```

`set` changes in-memory configuration only. Supported properties are `symbol`, `enabled`, `priority`, `format`, `dateStyle`, `timeStyle`, `timeZone`, `style`, and `popup`. Edit the config file to make changes persistent. Reload or restart discards transient changes.

`text` and `symbolPosition` currently require a configuration-file edit. The old `label` property fails with a removed-setting error; it is not an alias for `text`.

## Trigger events

```sh
sbar trigger <event> [<json>] [--socket <path>]
sbar trigger refresh '{"source":"manual"}'
```

Matching item IDs or refresh event names update native snapshots or rerun command items. Plugins receive all triggers. The optional payload must be valid JSON and is included in runtime events and plugin input.

## Subscribe to events

```sh
sbar subscribe [--socket <path>]
```

Streams JSON lines for configuration changes, provider values, and triggers until interrupted. Slow subscribers are disconnected.

## Stop the bar

```sh
sbar stop [--socket <path>]
```

`stop` acknowledges the request, then shuts down the bar, stops providers and child processes, closes panels, and removes the control socket. Use `--socket` to target an instance started with a custom configuration directory.

## Pomodoro timer

```fish
sbar pomodoro <status|start|pause|resume|toggle|reset|skip> [--socket <path>]
```

Inspect or control the shared timer. Every successful operation returns a snapshot in the usual response `value`: `phase`, `status`, `remainingSeconds`, `durationSeconds`, `progress`, `completedSessions`, `activeTiming`, `configuredTiming`, `resetRequired`, `autoStart`, and `sound`. Timing objects contain the three durations in minutes and `cyclesBeforeLongBreak`. `resetRequired` means a reload changed timing rules that will apply on Reset.

Commands require an active pomodoro item. Start only affects ready phases; Pause only affects running phases; Resume only affects paused phases. Repeating them otherwise succeeds without changing state. Toggle chooses the appropriate operation. Skip advances without crediting focus and leaves the next phase ready. Reset restarts the cycle in ready focus. See [Pomodoro](providers/pomodoro.md) for sleep and automatic transitions.

`query --diagnostics` also includes `pomodoroSoundError`, which is null unless a completion sound failed.

## Keep awake

```fish
sbar keep-awake <status|start|stop|toggle> [--duration <duration>] [--socket <path>]
```

Inspect or control keep awake. `start` without `--duration` lasts until stopped; `toggle` uses the configured `duration`. Durations are hours and minutes such as `15m`, `1h`, or `1h30m`, up to `24h`, and apply only to `start` and `toggle`. Every command returns `status`, `active`, `display`, `remainingSeconds`, and `expiresAt`, and requires an active keepAwake item. See [keep awake](providers/keep-awake.md).

## Microphone

```fish
sbar microphone <status|mute|unmute|toggle> [--socket <path>]
```

Inspect, mute, or unmute the default input device. Every command returns `status`, `muted`, `level` (a percentage, or null), and `name` (null without an input device), and works without a microphone item. Muting a device without a mute control sets its input volume to zero. See [microphone](providers/microphone.md#muting).

## Reminders list discovery

`sbar reminders lists` requests full Reminders permission if necessary and prints list IDs, titles and account metadata as JSON. It runs without a bar or control socket and does not read task contents. See [Reminders](providers/reminders.md#lists-and-permission) for selection and permission details.

## Agent activity

`agents report`, `agents list` and `agents dismiss` send requests through the control socket and wait for sbar's response. `agents setup` installs hooks or extensions into the config directory you choose. `agents doctor` finds the agent executable and checks the connection to sbar. See [agent activity](providers/agent-activity.md) for flags, JSON reports, ordering rules and hook trust.
