# Indicators bar

Microphone and camera recording indicators, a microphone mute toggle, Bluetooth device batteries, keep awake, a thermal and Low Power Mode warning, the keyboard input source, a countdown to the new year, and world clocks beside the local clock. The Bluetooth item asks for Bluetooth access on first start; nothing else needs permissions or setup.

From the repository root, in fish:

```fish
make build
.build/debug/sbar validate --config "$PWD/examples/indicators/config.json"
.build/debug/sbar start --config "$PWD/examples/indicators/config.json"
```

Start launches a bar. Avoid overlapping another bar during manual testing. This example uses its own configuration and control socket. In another terminal:

```fish
.build/debug/sbar microphone toggle --socket "$PWD/examples/indicators/control.sock"
.build/debug/sbar keep-awake start --duration 1h30m --socket "$PWD/examples/indicators/control.sock"
pmset -g assertions | grep 'sbar keep awake'
.build/debug/sbar keep-awake stop --socket "$PWD/examples/indicators/control.sock"
.build/debug/sbar set tokyo timeZone '"Australia/Sydney"' --socket "$PWD/examples/indicators/control.sock"
.build/debug/sbar stop --socket "$PWD/examples/indicators/control.sock"
```

Open Photo Booth or FaceTime: the camera symbol turns green, and the microphone turns orange while recording. Quit the app and both return to outlines. Set `hideWhenIdle` to `true` on both indicators and confirm the group disappears while nothing records.

The microphone toggle hides when no input device is connected. With one, click it or run `sbar microphone toggle`: the symbol turns into a red slashed microphone, and System Settings > Sound > Input shows the device muted or at zero volume. Toggle again to restore the previous level.

Connect a Magic Keyboard, mouse, or trackpad, or another Bluetooth Low Energy device with a battery: the Bluetooth item lists each device with its battery, and tints red when one is at 20% or lower. Compare with the Bluetooth menu in Control Center. It hides while nothing is connected.

Click the cup to open the keep awake popup and choose a duration; the cup fills and the item shows the time left. Right-click for Allow sleep. `pmset -g assertions` lists `sbar keep awake` only while it is on, and quitting sbar releases it.

The thermal item hides while the Mac runs normally. Turn on Low Power Mode in System Settings > Energy (or Battery) and a yellow leaf appears; turn it off and the item hides again. Set `hideWhenNominal` to `false` to see the nominal thermometer.

The input source hides while only one source is enabled. Enable a second layout in System Settings > Keyboard > Text Input, then click the item to cycle and right-click for Previous. Switching from the menu bar Input menu updates the item.

The countdown shows the days and hours to 1 January 2027 in the system time zone. To watch it pass, set `target` to a time a minute ahead, such as `2026-12-19T18:00`, add `"precision": "seconds"`, and save; the bar reloads and the text switches to `Happy new year` at the target.

Compare each clock with `TZ=Europe/London date +%H:%M` and the matching zones. Change the system time zone in System Settings and confirm only the local clock moves.

See [recording indicators](../../docs/providers/privacy.md), [microphone](../../docs/providers/microphone.md), [Bluetooth](../../docs/providers/bluetooth.md#battery-levels), [keep awake](../../docs/providers/keep-awake.md), [thermal state](../../docs/providers/thermal.md), [countdown](../../docs/providers/countdown.md), [input source](../../docs/providers/input-source.md), and [date and time](../../docs/providers/datetime.md#time-zones) for their settings.
