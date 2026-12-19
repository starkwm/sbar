# Input source

[Documentation index](../index.md#providers)

An `inputSource` item shows the selected keyboard input source as its primary language in capitals, such as `EN`, `FR`, or `JA`, with a `keyboard` symbol. A source without a language shows its name. Click the item to select the next enabled source; its context menu also has Next and Previous.

```json
{
  "id": "input",
  "type": "inputSource",
  "text": "{{name}}",
  "inputSource": { "hideWhenSingle": true }
}
```

Statuses are `available` and `unavailable`. `inputSource.tints` accepts both. `inputSource.symbols` accepts `available` (default `keyboard`) and `unavailable` (default `exclamationmark.triangle`), with [font and glyph support](../symbols.md). A top-level item `symbol` overrides these symbols. `showSymbol:false` hides the symbol; it defaults to `true`. `hideWhenSingle:true` hides the item while only one source is enabled; it defaults to `false`.

Template fields are `name` (the localized name, such as `British` or `Pinyin - Simplified`), `id` (such as `com.apple.keylayout.British`), `language`, `count` (enabled sources), `status`, and `available`. Languages alone cannot tell apart layouts such as U.S. and British; use `{{name}}` for those. Accessibility labels include the full name.

## Switching sources

Clicking an item without a `primaryAction` or `popup` selects the next source. Native `inputSource` actions switch from any item without starting a shell, even when no `inputSource` item is configured:

```json
{
  "id": "keyboard",
  "type": "text",
  "text": "⌨",
  "primaryAction": { "kind": "inputSource", "value": "next" },
  "secondaryAction": { "kind": "inputSource", "value": "previous" }
}
```

Values are `next` and `previous`. Both wrap around the enabled keyboard sources in the order macOS lists them, as in the Input menu. If the selected source is not in that list, `next` and `previous` select the first source. Failures appear in popups and `sbar query --diagnostics` as the last action error.

macOS can be unreliable when an application switches to Chinese, Japanese, or Korean input methods: the Input menu may change before typing does. Use the system keyboard shortcut for those sources if switching does not take effect.

## Refresh behavior

The provider uses the Text Input Sources API and follows its notifications for selection changes and for sources being enabled or disabled; there is no polling. Monitoring starts only while an input source item is active and is shared across items and displays. Event items follow changes; interval and manual items capture snapshots using the same refresh rules as other native providers. Reading and selecting sources needs no permissions.

See [common item settings](../configuration.md#items), [refresh policies](../configuration.md#refresh-policies), [actions](../actions.md), [styling](../styling.md), and [symbols](../symbols.md) for shared options.
