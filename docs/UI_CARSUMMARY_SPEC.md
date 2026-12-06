# CarSummary — realistic car/session card spec

A GT3-native replacement for Crucible's `CarStats`/`StatBars`. Same job — show the car
at a glance — but in engineering units instead of 0–10 RPG levels. Intended for the
new Vue session/garage screen; the existing Angular garage setup sheet
(`GT3RaceEvents`, `setupGroups`) stays as-is and is the place to *change* values.

Status: design sketch, not implemented.

## Goals

- Every number has a unit or is a percentage/ratio. No hidden "levels".
- Continuous scales. Bars only where the value really is a split or a proportion.
- Deltas compare against a named reference (stock, session best, another car), not
  against an upgrade.
- If GT3 does not measure it, show `—` or omit the row. Never invent a value
  (`docs/UI.md`, "The HUD never invents these values").
- Readable at 384 px and at 1280×720; scales with rem/UI scale.

## Layout (default)

Numbers in this sketch are illustrative, not the Scintilla's published figures.

```
┌─ YOUR CAR ─────────────────────────────────────────────┐
│ SCINTILLA GT3                         #7 · SRO GT3     │
│                                                        │
│ Power          612 hp      stock 604      +8           │
│ Torque         700 Nm      stock 690     +10           │
│ Mass         1,290 kg      stock 1,320   −30           │
│ Power/mass    2.11 kg/hp   stock 2.19    −0.08         │
│ Downforce      780 kg @ 200 km/h                       │
│                                                        │
│ ─────────────────────────────────────────────────────  │
│ Aero balance   F ████████░░░░░░ R        48 / 52 %     │
│ Brake bias     F ██████████░░░░ R        60 / 40 %     │
│                                                        │
│ SESSION                                                │
│ Fuel           62 L · 2.4 L/lap · 18 laps left         │
│ Aids           TC 7 · ABS 3                            │
│ Pressures      29 / 29 psi (cold)                      │
│ Wing           8°                                      │
└────────────────────────────────────────────────────────┘
```

- **Identity block** — car/config/class, no bars.
- **Spec block** — four to six scalar rows with value, unit and an optional delta.
- **Split block** — only true splits: aero balance, brake bias. One continuous bar,
  front filled in `--gt3-accent`, rear in `--gt3-dim`, with numbers at the ends.
- **Session block** — live/known values: fuel, aids, pressures, wing. Optional; drop
  the whole block in `compact`.

## Data contract

Lua should publish one `carSummary` object (same shape for the Vue route and any
Angular consumer):

```lua
carSummary = {
  name = "Scintilla GT3",
  config = "sro_gt3_sequential",
  class = "GT3",
  number = 7,
  spec = {
    { id="power",   label="Power",      value=612, unit="hp",    precision=0, better="higher", ref={value=604, label="stock"} },
    { id="torque",  label="Torque",     value=700, unit="Nm",    precision=0, better="higher", ref={value=690, label="stock"} },
    { id="mass",    label="Mass",       value=1290, unit="kg",   precision=0, better="lower",  ref={value=1320, label="stock"} },
    { id="pwrMass", label="Power/mass", value=2.11, unit="kg/hp", precision=2, better="lower", ref={value=2.19, label="stock"} },
    { id="downforce", label="Downforce", value=780, unit="kg",   precision=0, better="none",
      note="at 200 km/h" },  -- omit the row when not measured
  },
  splits = {
    { id="aero",  label="Aero balance", front=48, rear=52, unit="%" },
    { id="brake", label="Brake bias",   front=60, rear=40, unit="%" },
  },
  session = {
    fuelLitres = 62, fuelPerLap = 2.4, lapsLeft = 18,
    tc = 7, abs = 3,
    pressureFront = 29, pressureRear = 29, pressureUnit = "psi",
    wingDeg = 8,
  },
}
```

Rules for the publisher:

- `better` is `"higher" | "lower" | "none"`. It only decides the delta's colour and
  sign, never the number.
- `ref` is optional. No `ref` → no delta column for that row.
- Rounding happens once, in the UI, from `precision`.
- Omit a row entirely rather than sending `0` for an unknown.
- Values come from measurement where possible: setup from `gt3SessionFlow.lua`
  (`fuel`, `bias`, `tc`, `abs`, `frontPressure`, `rearPressure`, `wing`), fuel from
  `electrics.fuelVolume`/`fuelCapacity`, aids from `electrics`. Power/torque/mass/
  downforce are **not currently published** — add a small `gt3CarSpec` reader or
  author them per config; until then those rows stay out.

## Component API

Vue (the session screen):

```vue
<CarSummary :car="car" :session="session" :units="units" :compact="false" />
```

Angular (if it ever goes into `GT3RaceEvents`): expose the same object on `scope` and
render the same rows; no new payload shape.

Props:

| Prop | Type | Default | Meaning |
| --- | --- | --- | --- |
| `car` | object | `{}` | `carSummary` without `session` |
| `session` | object | `null` | live block; hidden when null |
| `units` | object | `{ volume: "L", pressure: "psi" }` | display conversion only |
| `compact` | boolean | `false` | identity + four spec rows; no splits/session |
| `reference` | string | `"stock"` | label of the delta column |

## States

| State | Rendering |
| --- | --- |
| No data | Label and `—`; the card keeps its shape, no zeroes |
| No reference | Value and unit only, no delta |
| Delta zero | Muted `=` or hidden (prop `showEqual`) |
| Delta better | `▲ +8` in `--gt3-white` |
| Delta worse | `▼ −22` in `--gt3-accent` |
| Split missing | Hide that bar; do not draw 50/50 |
| Overflow | Vertical scroll inside the panel, focus ring padded by 4 px |

Use the theme's existing convention (`--gt3-gain` white, `--gt3-loss` orange) rather
than traffic-light green/red; it reads as broadcast, not arcade. If a stronger signal
is wanted later, tint the arrow only, not the row.

## Visual rules

- Tokens only: `--gt3-panel`, `--gt3-line`, `--gt3-white`, `--gt3-dim`,
  `--gt3-faint`, `--gt3-accent`, `--gt3-font`.
- Tabular numerals on every value and delta.
- Split bar: 3 px tall, rounded 1 px, no segments, no hatching, no marker.
- No "tuned *", no gold grip marker, no legend of segment kinds.
- Minimum type 8 px (broadcast rule); labels 0.7 rem uppercase, values 0.95–1.1 rem.
- `compact`: labels 0.65 rem, no session block, no split bars.

## Behavior

- The card is non-interactive: no focus stops, no taps. The controller stays on the
  setup sheet.
- `compact` is for the results/match card and the grid comparison.
- In a grid comparison, reuse the same rows with `reference = "you"` and colour the
  arrow by `better`; do not fall back to red/blue blocks.

## Migration from Crucible's `StatBars`

| Keep | Replace | Drop |
| --- | --- | --- |
| Panel container, label/value grid, license-free structure | Ten discrete blocks → continuous or split bar | Segment legend |
| Delta concept | "now → with upgrade" → "value vs reference" | Gold "hold" marker |
| Compact variant | "more bars = lighter" → `better = "lower"` | Red "spins the wheels" hatching |
| Category icons | "level 7" → `612 hp` | "Tuned *" |

## Acceptance checklist

- [ ] Every rendered number has a unit, `%`, or an explicit ratio label.
- [ ] No row shows `0` for unknown data; unknown is `—` or absent.
- [ ] Deltas honour `better` and are signed and unit-suffixed.
- [ ] No segmented 0–10 bars, hatching, or level language anywhere.
- [ ] Split bars only for aero balance and brake bias.
- [ ] Fits 384 px wide without clipping; compact fits the match card.
- [ ] Uses only `--gt3-*` tokens; no new palette.
- [ ] Publisher omits unmeasured fields (power/torque/downforce until a reader exists).

## Open questions

1. Publish power/torque/mass/downforce from the vehicle config, or author them per
   setup? (Reader is the honest option; authoring drifts from the car.)
2. Is aero balance derivable from wing angle + config, or should it be a setup input?
3. Do we want a "vs session best" reference per field, or only "vs stock"?
