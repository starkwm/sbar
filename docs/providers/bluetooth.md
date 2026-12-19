# Bluetooth

[Documentation index](../index.md#providers)

A `bluetooth` item shows Bluetooth power state and connected device names:

```json
{
  "id": "bluetooth",
  "type": "bluetooth",
  "bluetooth": {
    "hideWhenDisconnected": true,
    "tints": {
      "connected": "#8AADF4",
      "unauthorized": "#ED8796"
    }
  }
}
```

With connected devices, the default text lists their names and status, such as
`Keyboard connected, Mouse connected`, sorted by name. Otherwise it shows
`Bluetooth on` or `Bluetooth off`. Denied or restricted access shows
`Bluetooth access denied`; missing hardware, read failures, or a resetting
controller show `Bluetooth unavailable`.

Use top-level `text: "Bluetooth {{status}}"` for a status label, include `{{names}}`
for connected device names, or use `text: ""` for an icon alone. `showSymbol`
defaults to `true`. Accessibility retains device names. Set `hideWhenDisconnected`
to `true` to hide the item when Bluetooth is off or has no connected devices.

`bluetooth.tints` and `bluetooth.symbols` accept `on`, `off`,
`connected`, `unauthorized`, and `unavailable`. Use a [device loop](../text-templates.md#vpn-services-and-bluetooth-devices)
such as `{{#devices}}{{name}} linked{{#separator}}, {{/separator}}{{/devices}}{{^devices}}{{value}}{{/devices}}`
for custom per-device labels. The old `bluetooth.labels` map is rejected.
The default symbols are `antenna.radiowaves.left.and.right` for on and connected,
`antenna.radiowaves.left.and.right.slash` for off, and `exclamationmark.triangle`
for access errors or unavailable data. Custom symbols and font glyphs work as
with other providers; a top-level item `symbol` overrides state symbols.

Monitoring starts only when a Bluetooth item is active. macOS may request
Bluetooth access at that point. The executable embeds the required usage
description. If access is denied, allow it in System Settings > Privacy &
Security > Bluetooth and restart sbar. Custom app bundles must also include
`NSBluetoothAlwaysUsageDescription` in their Info.plist. The provider waits for
the initial permission and power state before capturing refresh snapshots.

Power and authorization use Core Bluetooth. Device names and connections use
IOBluetooth's paired-device list and connection notifications. This covers
connected devices exposed by IOBluetooth, including new connections observed
while the provider is running. It does not scan, pair, connect, disconnect, or
change Bluetooth power. Devices exposed only through Bluetooth Low Energy
services may be absent.

## Battery levels

Connected devices include battery levels when macOS or the device reports one.
The default text does not show them; use template fields instead:

```json
{
  "id": "bluetooth",
  "type": "bluetooth",
  "text": "{{#devices}}{{name}}{{#battery}} {{battery}}%{{/battery}}{{#separator}}, {{/separator}}{{/devices}}{{^devices}}{{value}}{{/devices}}",
  "bluetooth": { "lowBatteryThreshold": 15, "tints": { "lowBattery": "#ED8796" } }
}
```

Inside a device loop, `battery` is the percentage, empty when unknown, and
`lowBattery` is `true` at or below `lowBatteryThreshold` (1–100, default 20).
Outside the loop, `lowestBattery` and `lowestBatteryName` describe the connected
device with the lowest known level, and are empty when no device reports one.
While that device is low, `tints.lowBattery` replaces the status tint.

Levels come from two sources:

- macOS publishes battery levels for many HID peripherals, including Apple
  keyboards, mice, and trackpads, in the I/O Registry. These are matched by
  Bluetooth address.
- Other Bluetooth Low Energy peripherals that implement the standard Battery
  Service are read through Core Bluetooth, matched by device name. sbar opens a
  local connection only to peripherals macOS already has connected, which leaves
  the system's connection in place, and subscribes to level changes where the
  device supports it. It never scans.

AirPods and other headsets report batteries through private interfaces and are
not included. Registry levels have no change notifications, so they refresh every
five minutes while a device is connected, and on any connection change.

Items share one monitor across displays. Device and power changes update event
items; interval and manual items capture snapshots as with other native
providers. Unavailable reads retry every two seconds.

See [common item settings](../configuration.md#items), [refresh policies](../configuration.md#refresh-policies), [styling](../styling.md), and [symbols](../symbols.md) for shared options.
