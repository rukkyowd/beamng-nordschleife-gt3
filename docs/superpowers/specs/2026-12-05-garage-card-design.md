# Garage card: pit-wall sheet (direction E)

Status: **built (2026-12-09).** The shipped garage card follows direction E; the mock stays the visual reference. Live states are in `docs/UI.md`.
Mock: `docs/mockups/apps_harness/garage-overhaul-e.html` (`?s=` state, `?w=636` compact).

## 1. The two problems

Measured in the live app, not estimated: the garage card is **1045 px tall in a 1048 px budget**, so it
scrolls, and every control carries the same weight — seven identical bordered steppers, four group
legends at the same size as the row labels, a status line as loud as the circuit name. Hierarchy is
flat because nothing is allowed to be quiet.

Target: the whole setup on one screen at 1920x1080, a reflow at 1280x720, and one thing that reads
first — the fuel figure.

## 2. Shape

Two panes inside one card: **brief (262 px) + sheet (428 px)**. Width instead of clicks. The brief is
reference data you read once per session (circuit, last run, who drives, grid slot); the sheet is what
you actually change. Splitting them lets the sheet give a value its own column instead of stacking a
label, a slider and a tooltip in 300 px.

Craft rules that do the work:

- **Ruled rows, no boxes.** Hairlines separate values; nothing is nested inside anything.
- **One shared numeric column**, right-aligned, so 37 / 60 / 7 / 3 / 29 / 28 / 8 read as a column.
- **Mono numerals** for every value, unit, range, delta, gap and the hero figure. Labels stay Archivo.
  This is the single cheapest change: it turns a settings form into a timing sheet.
- **A gutter rule on changed values** (2 px, accent) plus a signed delta and one diff line at the
  bottom. This replaces the per-row "was 62 / Undo" line that made rows uneven.
- **One hero figure**: `4.9 laps of fuel` at 30 px. It answers the question you came with.
- **One accent**, spent on the start button, changed markers and genuine states only. Everything else
  is ink, dim, or a rule.

## 3. Geometry, measured against the real layouts

| | 1920x1080 | 1280x720 |
|---|---|---|
| Card | 690 | 636 |
| Brief / sheet | 262 / 428 | 236 / 400 |
| Row pitch | 36 | 31 |
| Camera rail left edge | 1586 | 946 |
| Hard ceiling for the card | 1532 | **892** |

Measured card height in the mock — 690: 679 ready, 710 error, 916 diagnostics; 636: 605 ready, 629
applying, 651 error, 649 preset, 646 diagnostics — against 1080 and 720. Nothing scrolls and no row
overflows its column at either width.

- 636 at 720p is the widest card that clears the stock `simpleBrakeThermals` slot (x = 690) and
  `tyreWearThermals` (x = 722); ≥ 620 is the narrowest that still fits the range column. 636 is the
  intersection.
- `gt3RaceEvents` is entry 15 of 15 in every mission layout, so the stacking invariant holds at any
  width; nothing else needs reordering.

**Layout guard change.** `tools/layout_check.py` has `CARD_REGION = (40, 60, 540, 1040)`. The current
470 px card occupies x 54-524, so the region has 16 px of slack. At 690 the card reaches x = 744 and
the region would protect only 70 % of it — a future app appended above the overlay in the far strip
would pass the check. Change it to:

```python
CARD_REGION = (40, 60, 760, 1060)   # garage card at 690 + 16 px slack
```

The region is in frame-independent design px, so 760 covers the 690 footprint at both sizes. Re-run
`python tools/layout_check.py` after the CSS lands and expect PASS.

## 4. States

All of these already exist in `app.js`; the card just has to have somewhere to put them. No new
payload, no new Lua.

| State | Trigger | What the card does |
|---|---|---|
| loading | `!ready && !error` | Body absent. Three-bar skeleton + "Connecting…" + one line saying what is coming. No footer, no start. |
| ready | `ready` | Accent start button, no checks list, values live. |
| applying | `session.waiting` | Start reads "Applying setup…" and is grey. Rows drop to 45 % (70 % for changed rows), segments dim — matching `ng-disabled` on every control. Checks strip shows *Setup applied* waiting. |
| blocked | `readyChecks` not all ok | Checks strip above the start button: 3 items, ok/wait/bad dots, optional reason ("no scenery"). Start stays grey. The strip is the reason, not a separate dialog. |
| error | `session.error` | Red alert row **replaces** the start button: "Setup not applied" + reason + "Restart session". Checks all bad. No dead start button to press. |
| preset save | `presetSaving` | Inline name field in the sheet (24 chars, Enter saves, Esc cancels), transient note in the actions row. No dialog. |
| diagnostics | `diagOpen` | In-flow drawer above the meta row: dt/dd pairs, JSON, Dump log / Copy / Close. Collapsed by default via the stamp button. At 720p the JSON block is dropped; Copy JSON remains. |

Nothing new is a modal. The start button never moves.

## 5. Interaction

- **Steppers, not sliders.** Exact values (29 psi, 60 %, 8°) need a number you can read and a step you
  can trust; NN/g, Apple HIG and Microsoft all point the same way. Click or arrow one step; hold
  repeats after 250 ms then every 90 ms; pad d-pad does the same.
- **Range always visible** as quiet mono text; full range with the loaded default stays in the title
  and `aria-label` (`fieldRange()` already produces it).
- **Enter on a focused row** restores the loaded value — already `resetGarageField()`.
- **Start**: mouse and keyboard start immediately; there is no hold layer.
- Focus is visible on every control: rows, steppers, segments, start.

## 6. Spacing and type

One scale, 6 / 10 / 14 / 18 / 24 / 32, used for every gap in the card — no ad-hoc margins. Row pitch
36 (31 compact) because a step target and a line of text need that much; group heads get 18 above and
2 below so they read as headings, not as rows.

Type: value 17 (16) mono, label 12 (11.5), group head 9.5 caps at .16em, hero 30 (26). Only three
weights are used: 600, 700, 800.

**New asset:** one bundled OFL monospace face (IBM Plex Mono 500/700, latin subset, ~40 KB) declared in
`gt3-theme.css`. The mock uses the host font list; shipping must not depend on Consolas being present
in CEF.

## 7. Out of scope

No new tabs or steps, no side-by-side setup comparison, no drag-scrub input, no carbon/glow dressing,
no re-theme of the camera rail, no Lua change. The camera rail and the results dialog stay as they are.

## 8. Files

- `ui/modules/apps/GT3RaceEvents/app.html` — replace the `.garage-card` markup.
- `ui/modules/apps/GT3RaceEvents/session.css` — delete the garage card block (range track, presets,
  settings, footer, ~lines 60-400); keep the shared loading/status/focus conventions; take every colour
  from `gt3-theme.css` instead of the hardcoded `#ff6726` / `#111419`.
- `ui/modules/apps/GT3RaceEvents/app.js` — drop `setupTrackStyle` (it painted the slider fill); add the
  step-by-hold helper and bind the preset field to the existing functions. No new state.
- `tools/layout_check.py` — `CARD_REGION` (section 3).
- `ui/modules/apps/GT3Shared/fonts/` + `gt3-theme.css` — the mono face.

## 9. Verification

1. `python tools/layout_check.py` — PASS with the widened region.
2. `python tools/run_checks.py`.
3. Harness: every state at 690 and at 636; card height inside the stage at both (no scroll).
4. Keyboard-only pass: tab to each stepper, arrow steps, Enter restores, start reachable.
5. In game: start activates immediately and the focus ring is visible against the garage floor.

## 10. Approval

Built on 2026-12-09: direction E shipped in `app.html` / `session.css` / `app.js`
with the garage-card guard. This section is kept as the record.
