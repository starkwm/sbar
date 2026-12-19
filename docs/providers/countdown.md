# Countdown

[Documentation index](../index.md#providers)

A `countdown` item shows the time left until a target date, such as `12d 4h`, `3h 20m`, or `45m`, with an `hourglass` symbol. Once the target passes it shows `Passed` with `checkmark.circle`.

```json
{
  "id": "launch",
  "type": "countdown",
  "text": "Launch in {{value}}",
  "countdown": { "target": "2027-03-01T09:00", "precision": "minutes" }
}
```

`countdown.target` is required. It accepts an ISO 8601 date (`2027-01-01`, meaning midnight) or a date and time (`2027-01-01T09:00` or `2027-01-01T09:00:30`), optionally followed by `Z` or an offset such as `+05:30`. Without an offset, the item's top-level `timeZone` applies, as for [date and time items](datetime.md#time-zones); omit it to use the system time zone. Invalid dates, such as `2027-02-30`, are rejected.

`countdown.precision` sets the smallest unit shown: `days`, `hours`, `minutes` (default), or `seconds`. The text shows the two largest units down to that precision, and the remaining time rounds up to it, so a countdown with 30 seconds left shows `1m` rather than `0m`. With `seconds`, minutes and seconds read like `4m 05s`. Days are calendar days in the item's time zone, so a countdown to a date stays on whole days across daylight saving changes.

Statuses are `upcoming` and `passed`. `countdown.tints` accepts both. `countdown.symbols` accepts `upcoming` (default `hourglass`) and `passed` (default `checkmark.circle`), with [font and glyph support](../symbols.md). A top-level item `symbol` overrides these symbols. `showSymbol:false` hides the symbol; it defaults to `true`. `hideWhenPassed:true` hides the item once the target passes; it defaults to `false`.

Template fields are `days`, `hours`, `minutes`, and `seconds` (the rounded remaining time in those units, as displayed), `totalSeconds` (unrounded, rounded up to whole seconds), `status`, `passed`, and `target` (as configured). Use `{{#passed=true}}…{{/passed}}` to replace the `Passed` text, for example with `Launched`.

## Refresh behavior

Countdown items compute their text from the clock shared with `datetime` items, which ticks once a second while either is active; there is no per-item timer. A countdown passes within a second of its target and stays correct after sleep. Interval and manual refresh policies capture the time like datetime items. Countdown items have no shared value, so `sbar subscribe` does not emit events for them.

See [common item settings](../configuration.md#items), [refresh policies](../configuration.md#refresh-policies), [styling](../styling.md), and [symbols](../symbols.md) for shared options.
