# Thermal state

[Documentation index](../index.md#providers)

A `thermal` item warns when macOS reports thermal pressure or Low Power Mode is on. It stays hidden while the Mac runs normally, then shows a tinted thermometer with the state: `Fair`, `Serious`, or `Critical`. With Low Power Mode on and no pressure, it shows `Low Power` with a leaf.

```json
{
  "id": "thermal",
  "type": "thermal",
  "thermal": { "tints": { "fair": "#EBCB8B" } }
}
```

Statuses are `nominal`, `fair`, `serious`, and `critical`, as macOS reports them through `ProcessInfo.thermalState`. Apple describes `fair` as slightly elevated, `serious` as high enough that the system reduces performance, and `critical` as high enough that the system needs to cool down. Low Power Mode is a separate flag rather than a status; pressure takes precedence over it for the symbol and tint, and the text then reads, for example, `Serious · Low Power`.

`thermal.symbols` accepts `nominal` (default `thermometer.low`), `fair` (`thermometer.medium`), `serious` (`thermometer.high`), `critical` (`flame.fill`), and `lowPower` (`leaf.fill`), with [font and glyph support](../symbols.md). A top-level item `symbol` overrides these symbols. `thermal.tints` accepts the same keys; defaults are yellow `#FFD60A` for `fair` and `lowPower`, orange `#FF9F0A` for `serious`, red `#FF453A` for `critical`, and none for `nominal`. `showSymbol:false` hides the symbol; it defaults to `true`. `hideWhenNominal` defaults to `true`: the item hides while the state is nominal and Low Power Mode is off. Set it to `false` to keep the item visible.

Template fields are `status`, `nominal`, `throttled` (`true` for `serious` or `critical`), and `lowPower`. Accessibility labels include the state.

## Refresh behavior

The provider reads `ProcessInfo` and follows its thermal state and power state notifications; there is no polling. Monitoring starts only while a thermal item is active and is shared across items and displays. Event items follow changes; interval and manual items capture snapshots using the same refresh rules as other native providers. No permissions are needed.

macOS reports the overall thermal state, not temperatures or fan speeds. Low Power Mode is available on Macs that offer it in System Settings > Battery or Energy.

See [common item settings](../configuration.md#items), [refresh policies](../configuration.md#refresh-policies), [styling](../styling.md), and [symbols](../symbols.md) for shared options.
