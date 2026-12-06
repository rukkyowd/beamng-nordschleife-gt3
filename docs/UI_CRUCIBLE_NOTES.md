# Crucible UI — teardown and reuse notes

Source read: `C:\Users\Paul\Downloads\beamngCrucible\ui` and the Lua that feeds it
(`lua/ge/extensions/beamngCrucible/`), 2026-12-05.

Crucible is built against BeamNG **0.40+**'s Vue UI (`ui/ui-vue/mods/`). The GT3 mod
currently ships AngularJS HUD apps only (`ui/modules/apps/*`) plus the full-screen
`GT3RaceEvents` overlay. These notes record what is worth borrowing if we add a Vue
screen, and what is Crucible-specific and should stay behind.

## Two separate UI systems

### 1. Full-screen Vue game screen

`ui/ui-vue/mods/beamngCrucible/` — ~20 Vue components plus 5 JS helpers.

| File | Role |
| --- | --- |
| `index.js` | Registers the route `beamngCrucible` (`/beamngCrucible`) in both the front end and Lua |
| `RunScreen.vue` | Shell: safe area, rem/UI-scale sizing, header (round pips, clock, credits), scrolling body, loader-on-black |
| `PreviewView.vue` | Pre-run summary, seed, car choice, bet, start |
| `BreakView.vue` | Three-step break: Results → Shop & tune → Grid & bet |
| `ResultsView.vue` | Broadcast-style classification board + your round panel |
| `FinalView.vue` | Champion banner, final results, match card, save-as-image |
| `ShopView.vue`, `TuneView.vue`, `GridView.vue` | Meta-game screens |
| `MatchCard.vue` | Shareable run card, also used as the poster for PNG capture |
| `TrackCard.vue` | SVG track line, corner labels, start arrow, elevation profile, surface facts |
| `StatBars.vue`, `CarStats.vue` | Ten-segment stat bars with fitted-part previews |
| `TimesTable.vue`, `LoaderView.vue` | Per-round times; grid-spawn progress |
| `LoadoutBar.vue`, `PartTiles.vue`, `PackageCard.vue`, `PackageDetail.vue`, `PredictionPicker.vue` | Upgrade meta-game |
| `controls.js`, `focus.js`, `Prompts.vue` | Controller-first navigation layer |
| `actions.js` | Validated `runRaw` calls into Lua |
| `categoryIcons.js` | Category → game icon map, `asList` helper for Lua's empty-table-as-object |

`index.js` registration (the screen only works when both halves are registered):

```js
window.bngRoutes.add([{ path: sourceId, routes }])
await lua.extensions.ui_router_routeManager.registerModRoutes(sourceId, toLuaRoutes(routes))
```

The route's `meta` is what makes it a real full-screen screen:

```js
meta: {
  infoBar: { visible: false, showSysInfo: false },
  topBar: { visible: false },
  uiApps: { shown: false },
  luaRoute: { title: "Crucible", backTarget: "pause" },
}
```

`onUnload` removes the front-end routes and calls `unregisterModRoutes(..., { fallbackRoute: "play" })`.

### 2. Vue HUD app

`ui/modules/apps/beamngCrucibleRaceHud/` — one in-game app written as a Vue SFC:

- `app.json` declares `domElement: "<beamng-crucible-race-hud>"`, `directive: "beamngCrucibleRaceHud"`, `isAuxiliary: true`, `interactive: "no"`.
- `app.vue` subscribes with `useEvents().on("beamngCrucibleRaceHud", ...)`; Lua pushes the payload 5×/sec.
- Proves Vue SFCs and AngularJS apps can coexist in the same mod.

### Lua data/action layer

`lua/ge/extensions/beamngCrucible/runView.lua` builds the screen's view model.
`crucibleMode.lua` owns transport:

| Direction | Mechanism |
| --- | --- |
| Lua → screen | `guihooks.trigger("beamngCrucibleRun", view())` after every save |
| Lua → screen (clock) | `guihooks.trigger("beamngCrucibleClock", { left })` every second of a break |
| Screen → Lua | `runRaw("beamngCrucible_crucibleMode.<fn>(...)")`, arguments regex-validated, returns a table or a refusal string |
| Open/close | `ui_router.navigate("beamngCrucible")` / `ui_router.navigate("play")` |

The screen is re-opened by Lua when the game returns to the `play` route (e.g. after
the pause menu); Escape opens the pause menu. It is hidden while a round is actually
being driven.

## What is worth taking

| Piece | Files | Fit for GT3 |
| --- | --- | --- |
| Full-screen shell | `RunScreen.vue` | **High.** GT3 has no in-game menu/results route; only HUD panels and the `GT3RaceEvents` overlay. |
| Controller layer | `controls.js`, `focus.js`, `Prompts.vue` | **High.** Complete tap/hold scheme, prompts, refusal text, keyboard Space, right-stick scroll. |
| Results board | `ResultsView.vue` | **High.** Podium colours, places gained, purple fastest lap, player row; maps onto `GT3RaceState.standings`. |
| Shareable match card | `MatchCard.vue`, `FinalView.vue` save flow | **High.** Poster layout + game screenshot + saved-file note; needs a small Lua capture hook. |
| Track card | `TrackCard.vue` | **Medium-high.** GT3 already has a map app and a surface model to feed the facts/profile. |
| Stat/setup bars | `StatBars.vue`, `CarStats.vue` | **High** for a garage/setup screen; preview deltas and power-spin hatching are directly reusable. |
| Times table | `TimesTable.vue` | Medium. Per-session/round times against a baseline. |
| Spawn/warmup loader | `LoaderView.vue` | Medium. GT3 already publishes warmup blockers; the phased bar is the reusable part. |
| Vue HUD app pattern | `app.vue` + `app.json` | Medium. Use for *new* widgets only. Do not migrate the tested Angular suite (0.13 ms/frame). |

### Not worth taking

- `ShopView`, `TuneView`, `PackageCard`, `PackageDetail`, `LoadoutBar`, `PartTiles`,
  `PredictionPicker`, `GridView` — Crucible's upgrade/economy/bet meta-game.
- Crucible's amber-on-dark palette. Keep the GT3 frosted broadcast language
  (`ui/modules/apps/GT3Shared/gt3-theme.css`).
- The run/economy model and Crucible's Lua modules.

## 0.40 integration checklist and gotchas

1. **Version.** `ui-vue` routes need BeamNG 0.40+. Check the installed game version
   before committing to this path.
2. **Dual registration.** `window.bngRoutes.add` alone is not enough; Lua's
   `ui_router_routeManager.registerModRoutes` must succeed. Remove both on unload.
3. **Route meta.** Hide `infoBar`, `topBar` and `uiApps` for a true full-screen route;
   set `luaRoute.backTarget: "pause"`.
4. **Data flow.** Push view models from Lua with `guihooks.trigger`; read them with
   `useBridge().events` (or `useEvents()`). Call back with `runRaw` through a small
   `actions.js`, never by interpolating unvalidated strings.
5. **Lua empty tables.** Lua sends `{}` as an object; use an `asList()` helper on
   every list-shaped field.
6. **Controller ownership.** Put `useUINavScope` on the screen root and handle A/B in
   the view (`controls.js`). A child with `v-bng-on-ui-nav:ok` steals A and breaks
   hold-to-confirm.
7. **Tracker registration.** `navOn` must also register each event with
   `useUINavTracker`; otherwise real X / LT / RT / LB / RB / right-stick events never
   reach the screen (tests that call `guihooks.trigger` can mask this).
8. **Focus.** Use `v-focus-once`, not `v-bng-focus-if` (the latter snaps focus back on
   every re-render). Never disable the focused button while an action runs; a disabled
   button drops focus.
9. **Scrolling and rings.** Use `overflow: clip` on the screen and the `-4px` margin /
   `4px` padding trick on scrolling columns so focus rings are not clipped.
10. **Sizing.** The screen uses `position: absolute; inset: 0`, `--safezone` padding,
    rem = the player's UI scale, and a content cap of 100rem.
11. **Packaging.** `tools/build_release.py` ships all of `ui/` recursively, so a
    `ui/ui-vue/...` tree is included automatically. It will also ship any `.vue`
    source and helper JS without complaint, so keep tooling out of `ui/`.
12. **Checks.** `tools/run_checks.py` currently only `node --check`s
    `ui/modules/apps/*/app.js`. A Vue tree needs its own syntax/import check added to
    the gate.
13. **Licensing.** The Crucible folder has no license file. Reimplement or credit and
    ask before copying code into this mod.

## Suggested first build

A **GT3 post-race / session screen** as a Vue route (`ui/ui-vue/mods/gt3Session/`):

1. `SessionScreen.vue` from the `RunScreen` shell, themed with the GT3 tokens.
2. A `ResultsView`-style classification fed by a new `gt3SessionView.lua` shaped from
   `GT3RaceState`.
3. `MatchCard` for a shareable result image.
4. `TrackCard` from the existing map/surface data.
5. `controls.js` / `focus.js` / `Prompts.vue` unchanged.
6. Lua opens the route on `FINISHED`; Escape/Continue returns to `play`.

This is isolated from the working HUD, and it uses the highest-value pieces from
Crucible without pulling in the meta-game.

## See also

- [`UI_CARSUMMARY_SPEC.md`](UI_CARSUMMARY_SPEC.md) — realistic replacement for
  `CarStats`/`StatBars`: engineering units, split bars, value-vs-reference deltas.
