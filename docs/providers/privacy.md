# Recording indicators

[Documentation index](../index.md#providers)

A `privacy` item lights up while any application records from a microphone or uses a camera, like the macOS privacy indicators. Each item shows one sensor; `privacy.sensor` accepts `microphone` (default) or `camera`. To mute the microphone or show its input volume, use a [microphone](microphone.md) item instead. Use a group to show both sensors:

```json
{
  "id": "recording",
  "type": "group",
  "itemSpacing": 2,
  "children": [
    { "id": "microphone", "type": "privacy" },
    { "id": "camera", "type": "privacy", "privacy": { "sensor": "camera", "hideWhenIdle": true } }
  ]
}
```

Items show a symbol without text. Statuses are `active`, `idle`, and `unavailable`:

| Status | Microphone | Camera | Default tint |
| --- | --- | --- | --- |
| `active` | `mic.fill` | `video.fill` | `#FF9F0A` (microphone) or `#30D158` (camera) |
| `idle` | `mic` | `video` | Item style |
| `unavailable` | `mic.slash` | `video.slash` | Item style |

`privacy.tints` accepts the three status names; a configured `active` tint replaces the indicator colour. `privacy.symbols` accepts `active`, `idle`, and `unavailable`, with [font and glyph support](../symbols.md). A top-level item `symbol` overrides these symbols. `showSymbol:false` hides the symbol; it defaults to `true`. `hideWhenIdle:true` hides an idle sensor while keeping read failures visible; it defaults to `false`. A group whose children are all hidden is hidden too.

Template fields are `status` and `active` for the selected sensor, `available`, and `microphone` and `camera`, which are `true` while that sensor is in use whatever the item selects. `{{value}}` is empty. For example, `"text": "{{#active}}REC{{/active}}"` adds a label while recording. Accessibility labels say whether the sensor is in use, such as `Microphone in use`. CLI provider values and subscription events summarize both sensors, such as `Camera in use`.

Microphone use comes from Core Audio's per-process input state, counting a process only while it records from an input device. Siri listening through the speakers does not count, matching the macOS indicator. Camera use comes from CoreMediaIO's running state for each camera. Both follow change notifications, including added and removed devices and audio service restarts; there is no polling. Failed reads retry every two seconds.

The provider reads device and process properties only. It does not open a stream, so macOS does not ask for microphone or camera access. It cannot name the application using a camera. Monitoring starts only while a privacy item is active and is shared across items and displays. Event items follow changes; interval and manual items capture snapshots using the same refresh rules as other native providers.

See [common item settings](../configuration.md#items), [refresh policies](../configuration.md#refresh-policies), [styling](../styling.md), and [symbols](../symbols.md) for shared options.
