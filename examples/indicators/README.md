# Indicators bar

World clocks beside the local clock. No external setup or permissions are needed.

From the repository root, in fish:

```fish
make build
.build/debug/sbar validate --config "$PWD/examples/indicators/config.json"
.build/debug/sbar start --config "$PWD/examples/indicators/config.json"
```

Start launches a bar. Avoid overlapping another bar during manual testing. This example uses its own configuration and control socket. In another terminal:

```fish
.build/debug/sbar set tokyo timeZone '"Australia/Sydney"' --socket "$PWD/examples/indicators/control.sock"
.build/debug/sbar stop --socket "$PWD/examples/indicators/control.sock"
```

Compare each clock with `TZ=Europe/London date +%H:%M` and the matching zones. Change the system time zone in System Settings and confirm only the local clock moves.

See [date and time](../../docs/providers/datetime.md#time-zones) for time zone settings.
