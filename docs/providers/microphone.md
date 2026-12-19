# Microphone

[Documentation index](../index.md#providers)

A `microphone` item shows the default input device's volume and mute state, such as `Microphone 60%` with `mic.fill`, or `Microphone muted` with `mic.slash.fill`. Click it to toggle mute; its context menu also has Mute and Unmute. For an indicator of apps currently recording, see [recording indicators](privacy.md).

```json
{
  "id": "mic",
  "type": "microphone",
  "text": "",
  "microphone": { "tints": { "muted": "#BF616A" }, "hideWhenUnavailable": true }
}
```

Statuses are `available`, `muted`, `fixed` (an input sbar cannot mute, because it has neither a mute control nor a settable volume), and `unavailable` (no input device). `microphone.tints` accepts all four. `microphone.symbols` accepts `available` and `fixed` (default `mic.fill`), `muted` (`mic.slash.fill`), and `unavailable` (`mic.slash`), with [font and glyph support](../symbols.md). A top-level item `symbol` overrides these symbols. `showSymbol:false` hides the symbol; it defaults to `true`. `hideWhenUnavailable:true` hides the item while there is no input device, as on a Mac mini without a microphone attached; it defaults to `false`.

Default text is `Microphone N%`, `Microphone muted`, `Microphone on` for inputs without a readable volume, or `No input`. Template fields are `name` (the device name), `level` (input volume as a percentage, empty when unreadable), `muted`, `status`, and `available`. Accessibility labels include the device name.

## Muting

Clicking an item without a `primaryAction` or `popup` toggles mute. Native `microphone` actions mute from any item without starting a shell, even when no `microphone` item is configured:

```json
{
  "id": "mute",
  "type": "text",
  "text": "Mute",
  "primaryAction": { "kind": "microphone", "value": "toggle" }
}
```

Values are `mute`, `unmute`, and `toggle`. `sbar microphone` runs the same operations from a shell or a keyboard shortcut tool; see the [CLI](../cli.md#microphone).

sbar uses the device's mute control when it has one. Many built-in and USB microphones do not; for those, muting sets the input volume to zero and unmuting restores the previous level, or 50% if sbar did not save one, such as after a restart. Such devices also count as muted whenever their input volume is zero. Mute changes the default input device, so it applies to every app using it; apps that select a specific device are affected only when it is the default.

## Refresh behavior

The provider uses Core Audio listeners for the default input device and for that device's volume and mute; there is no polling. Switching the default input, such as by connecting a headset, moves monitoring to the new device. Monitoring starts only while a microphone item is active and is shared across items and displays. Event items follow changes; interval and manual items capture snapshots using the same refresh rules as other native providers. Reading and changing the input volume needs no permissions.

See [common item settings](../configuration.md#items), [refresh policies](../configuration.md#refresh-policies), [actions](../actions.md), [styling](../styling.md), and [symbols](../symbols.md) for shared options.
