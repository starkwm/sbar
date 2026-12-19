# Keep awake

[Documentation index](../index.md#providers)

A `keepAwake` item keeps the Mac from sleeping while it is on, like `caffeinate`. Click it to turn it on or off. While on, it shows a filled `cup.and.saucer.fill` symbol and, for a timed session, the time left, such as `45m` or `1h 5m`. While off, it shows `cup.and.saucer` without text.

```json
{
  "id": "awake",
  "type": "keepAwake",
  "keepAwake": { "duration": "1h", "display": false, "tints": { "on": "#EBCB8B" } }
}
```

Every keepAwake item controls one shared session, so `duration` and `display` must match wherever they are set:

| Setting | Default | Meaning |
| --- | --- | --- |
| `duration` | `null` | Length of a session started by clicking or `toggle`, such as `15m`, `1h`, or `1h30m`, up to `24h`. `null` lasts until turned off. |
| `display` | `false` | Also keep the display on. Otherwise only idle system sleep is prevented, and the display can still sleep. |

`keepAwake.tints` and `keepAwake.symbols` accept `on` and `off`, with [font and glyph support](../symbols.md). A top-level item `symbol` overrides these symbols. `showSymbol:false` hides the symbol; it defaults to `true`. `hideWhenOff:true` hides the item while off; it defaults to `false`. Use a popup or `primaryAction` on the item to replace the click toggle.

Template fields are `status` (`on` or `off`), `active`, `remaining` (such as `1h 5m`, empty without a deadline), `remainingSeconds`, `indefinite`, and `display`. Remaining time is rounded up to the minute and updates when the minute changes. Accessibility labels describe the session, such as `Keeping the Mac awake, 45m left`.

## Controls

Native `keepAwake` actions control the session without starting a shell:

| Value | Effect |
| --- | --- |
| `start` | Keep awake until turned off |
| `start:<duration>` | Keep awake for a duration such as `start:15m` or `start:1h30m` |
| `stop` | Allow sleep |
| `toggle` | Stop when on, otherwise start for the configured `duration` |

Starting while on replaces the current session. The context menu offers Keep awake, Keep awake for 1 hour, and Allow sleep. Actions and commands require an active keepAwake item.

```fish
sbar keep-awake <status|start|stop|toggle> [--duration <duration>] [--socket <path>]
```

`--duration` applies to `start` and `toggle`. Every command returns `status`, `active`, `display`, `remainingSeconds`, and `expiresAt` (an ISO 8601 time, or null without a deadline).

## Sleep and limitations

sbar holds a single power assertion named `sbar keep awake`, which `pmset -g assertions` lists. Timed sessions end at a wall-clock deadline: if the Mac sleeps anyway, for example when a laptop lid closes, a session that expired during sleep ends on wake. Closing the lid still sleeps the Mac, and keep awake does not change Energy settings. Changing `display` while on takes effect immediately. Reloads keep the session. Removing the last keepAwake item, stopping sbar, or quitting releases the assertion; restarting sbar starts with keep awake off. No permissions are needed.

See [common item settings](../configuration.md#items), [actions](../actions.md), [styling](../styling.md), and [symbols](../symbols.md) for shared options.
