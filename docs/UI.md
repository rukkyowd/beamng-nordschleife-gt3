# GT3 Broadcast HUD — app suite v4

The race HUD is a set of independent BeamNG UI apps. They share one payload
(`GT3RaceState`, v4), one visual language (frosted glass `rgba(6,8,11,.58)`-`rgba(4,6,9,.68)`
with 8 px blur, a single hardened `--gt3-text-shadow`, Archivo SemiExpanded and tabular
numerals) and one layout. All colours, fonts and contrast come from
`ui/modules/apps/GT3Shared/gt3-theme.css` (`--gt3-*`); no app re-declares fonts or tokens.
Empty fields and chips collapse. Orange marks the player pip, purple marks field-best
sectors, amber marks personal bests, flag-green marks flags, ahead/loss are white/orange.
The garage launch keeps this broadcast HUD and the car's own cockpit lens: the stock
driver camera, no clean-screen layout and no zoom. During LAUNCH and the formation the
tower, leaderboard and ticker show the parked grid; the race-only apps stay hidden. The
roller door plays a WAV on the Begin click.

![Full HUD preview](mockups/apps_harness/preview_full.png)

## Apps

| Folder | Element | Size (design px) | Purpose |
| --- | --- | --- | --- |
| `GT3Tower` | `<gt3-tower>` | 300 x 318 | Optional compact running order (flag lamp, lap x/y, sector-ticked lap bar, gap to leader, position-change arrows, lapped markers). Not in the default layout: the leaderboard carries the same data with more columns. |
| `GT3Timing` | `<gt3-timing>` | 384 x 144 | Player race panel: position, gaps ahead/behind, last/best lap, running lap clock, S1-S3, flag state and lap counter in the live strip. **Live delta** `Δ +x.xx/−x.xx` against the player's fastest-lap reference trace appears after ~3 s on a lap; per-sector delta vs `sectorBest` is shown even before a full reference exists. Sectors off the personal best are tinted; matched bests are highlighted. Frosted glass container. Local yellow reads `LOCAL YELLOW · S<n>` with striped strip. |
| `GT3Leaderboard` | `<gt3-leaderboard>` | 400 x 300 | Full timing board in the CMRT/ACC convention: POS / INT / LAST / GAP / BEST, 40 s position arrows, lap-down markers, fastest-lap dot, top-3 podium tint and PIT / BLUE row tags. Slim 22 px rows and translucent orange player highlight. **Local yellow**: striped `YELLOW S<n>` pill. |
| `GT3Relative` | `<gt3-relative>` | 384 x 168 | The five cars around the player with signed gaps, PIT / BLUE tags, a 1.2 s row flash for position changes, plus ABS / TC / map / pit limiter / fuel. Low fuel turns amber and critical fuel red. Translucent player row with left orange pip. **Gap-trend ring buffer** adds ▼/▲ closing/opening chevrons; **battle highlight** lights an adjacent car within 1.0 s. **Fuel-to-end**: `fuelPerLap` rolling average + `fuelToEnd` + short flag. |
| `GT3Cluster` | `<gt3-cluster>` | 384 x 106 | Race-panel cluster: gear, speed ring, RPM ring, shift lights, available driver-aid chips, and a fuel readout with low/critical tint and percentage bar. **Fuel-to-end**: rolling `fuelPerLap` + `fuelToEnd` chip. Standardized 384 px width. Works without any race Lua. |
| `GT3TrackMap` | `<gt3-track-map>` | 240 x 220 | Circuit outline, live dots, player pulse, sector ticks, start-line tick, lap progress and a player position / gap footer. Frosted glass GPS panel. **Local yellow**: highlighted striped sector range on the lap bar + `YELLOW S<n>` header tag. |
| `GT3Draft` | `<gt3-draft>` | 384 x 44 | Slipstream level, gap and gap trend (closing / dropping / holding). Standardized 384 px width. With no target it becomes a full-width CLEAN AIR strip instead of collapsing. |
| `GT3Ticker` | `<gt3-ticker>` | 560 x 32 | Race-control feed: flag / battle / pit / lap messages with priority colours, lap counter, clock and a 7 s hold bar on live messages. Floating frosted glass pill. |
| `GT3RaceEvents` | `<gt3-race-events>` | full screen | Position, fastest-lap, final-lap, flag and blue-flag wipes, race intro, finish card. Screen events rendered as non-intrusive 44 px top-center badges. |
| `GT3Pilot` | `<gt3-pilot>` | 330 x 430 | AI diagnostics drawer (closed by default): focused-opponent selector, status/phase pills, position/gap/last/best strip, governor zone and tactic, speed/lateral-G/grip metrics, throttle/brake/steering bars, and a reload action. Frosted glass container. |
| `GT3RaceControl` | `<gt3-race-control>` | full screen | Legacy all-in-one HUD kept for existing layouts. Screen wipes and intro updated to match the frosted glass and top-badge specs. |
| `GT3CrewChief` | `<gt3-crew-chief>` | 240 x 60 | Race-engineer radio: priority-ordered flag/lap/position/gap/aid/fuel/reliability calls, played through the engine intercom channel (`lua/ge/extensions/gt3CrewChief.lua`), with a visual mini-HUD equalizer and an opt-in diagnostics panel. See `docs/CREWCHIEF.md`. |

`GT3Shared/` is not an app: it holds `gt3-theme.css` (the shared frosted-glass
theme, fonts, `--gt3-*` tokens, hardened text shadow, 8px type floor, brighter
dim/faint text, true `--gt3-flag-green`) and the bundled Archivo fonts (SIL OFL,
see `GT3Shared/fonts/OFL-NOTICE.txt`). Every app links it.

## Layouts

`settings/ui_apps/layouts/mission/aiRace.uilayout.json` and
`aiRaceMission.uilayout.json` place the suite for a 1920x1080 screen:

- left: leaderboard (top, 400x300), damage (bottom-anchored 320px, 168.75x300), crew chief mini-HUD (bottom 240px, 240x60), track map (bottom 20px, 240x220)
- right: unified 384 px stack with live timing at the top and draft, relative, and cluster at bottom offsets 294 px, 126 px, and 20 px
- bottom centre: floating race-control ticker (560x32) centered in the free gap between the left map and right stack (left 260px, right 404px, margin auto), pilot drawer above it
- middle: G-meter (top centre-left), race countdown (centre), tyre wear (bottom 240px) and brake thermals (bottom 430px) right of the cluster stack

**Responsive / compact.** `aiRaceMissionCompact.uilayout.json`
(`type: aiRaceMissionCompact`) is a short-screen reflow (1280x720-class). The
full-screen `GT3RaceEvents` overlay measures `window.innerHeight` /
`clientHeight` and calls `extensions.gt3RaceControl.setCompactLayout(<bool>)`;
Lua switches between `aiRaceMission` and `aiRaceMissionCompact`. Apps also
self-scale to their element (`updateFrame`: scale + reflow, re-clamped on
resize). The compact layout shrinks the leaderboard, map and ticker, moves
thermals in, and keeps the core five apps readable.

`lua/ge/extensions/gt3RaceControl.lua` re-asserts the desired layout while
the mission is in the foreground. This gives the broadcast its own layout key
and preserves saved generic `aiRace` layouts. `isOurLayout(key)` accepts any
`aiRaceMission*` prefix, so `aiRaceMissionCompact` and user-saved variants are
not overridden; only packaged base/compact keys are re-asserted.

**Cockpit garage.** The garage card starts closed. In the cockpit, two UI
screens sit at the top corners: the left is the car (fuel, bias, TC, ABS,
wing, pressures, tyres) and the right is the session (grid, driver, last run,
fuel laps, Start Race). A click on either screen seats the wide Pit box and
opens the card as a right-hand drawer; the card focuses the pane the screen
names (setup or session), marked by a thin accent line. `View bay` closes the
drawer. The camera rail hides behind the open card and returns with the bay;
the cockpit puts it below the right screen so the two never overlap.

**Paint order matters for input.** Every other app is a slot stacked over the
full-screen `GT3RaceEvents` overlay, and a hidden slot still keeps its hit box:
`visibility: hidden` panels were swallowing clicks meant for the garage card and
camera buttons. `gt3RaceEvents` is therefore the **last** entry in every
layout's `apps` array (topmost), and `session.css` additionally sets
`pointer-events: none` on `[id^="bng-app-slot_"]` while the garage or
rolling-start view owns the screen. `python tools/layout_check.py` enforces the
ordering and fails if a slot overlapping the garage screens, card, toggle or
camera regions is stacked above the overlay. See `docs/TROUBLESHOOTING.md`.

### Garage camera modes

The garage opens in the cockpit: the stock `driver` camera, with the two
session screens drawn over the driver's eye. The camera group offers seven
views, driven by `extensions.gt3SessionFlow.setCamera(token, mode)` and
remembered in `settings/gt3-session-intent.json`. The load always seats the
cockpit; the remembered camera is only the error fallback after a failed start.
Every mode except `cockpit`
and `drone` drives the **global free camera** in the garage (`pit` uses it);
outside the garage `pit` falls back to the stock orbit. `core_camera.setPosRot` only moves the free camera, so the
mode switches with `commands.setFreeCamera()` and retries (three times, then logs
`Trackside camera did not engage`) if it did not take.

| Mode | Camera | Notes |
| --- | --- | --- |
| `cockpit` | stock `driver` camera | The garage's default view: the driver's eye, with the two screens at the top corners. The left screen opens the car setup and the right screen the session side; both fly from the driver's eye back to the wide Pit box and open the card as a right-hand drawer. The launch seats the same camera. |
| `pit` | global free camera | The wide view in the pit box: back and high enough that both tyre stacks clear the car, because the stock orbit centres the car under the garage card. A click made before the car is ready is kept and seated when the garage opens. Also releases any followed car. |
| `trackside` | global free camera | Surveyed station camera: 60 m ahead of the car (20 m when it is parked), 9 m off the road centre and 3.2 m up, on the **outside of the bend** (centre-drift test over ±12 m) or the wider shoulder on a straight. It holds while the car approaches and passes, then cuts to the next station once the car is 120 m past. The rolling-start reveal uses the same shot: it follows the player's car through one station (about 13 m as the car draws level) and cuts forward for the lamps. When the sightline from the car is blocked (crests and roadside trees, most of the Nordschleife) the station steps back to 45, 30 or 20 m so the shoulder shot survives instead of collapsing onto the road. |
| `chase` | global free camera | Behind the car, 3 m up: 8 m back at rest, pulling back with speed to 13.1 m at 95 km/h and 14.4 m at 120 km/h (14 m cap plus the 3 m rise; measured in game). |
| `gantry` | global free camera | Fixed on the start gantry 14 m before the line, 6 m to the side and 5 m up, looking down the approach. |
| `frame` | global free camera | Showcase shot for the garage: four authored angles (front three-quarter, rear three-quarter, rear wing, front wheel), chosen from the rail and published as `cameraAngle`. The rear angles are the wide shots; the front three-quarter stays inside the shut door 2.85 m ahead of the car. Always frames the player's car. |
| `drone` | `chaseDrone` | The external **`fpv_cam_drone`** mod's FPV camera mode. The mod must be installed and enabled; without it the button logs `camera drone unavailable` and keeps the current view. The mod owns the in-camera controls (`C` cycles vehicle cameras, `Alt+F` toggles manual FPV / auto chase). |

The rail is live for the whole garage: `pit` and `frame` work before the car is
ready, the other modes (including `cockpit`) wait for it and say so in their
tooltip. It adds the
`Me` / `Leader` / `Next` target chips in `trackside` and `chase`, and the angle
control only in `frame`. Fullscreen preview swaps it for a compact seven-button
strip, and the rail dims after four seconds without a pointer over it. A car parked in its pit
box is off the surveyed route, so `trackside` there is a low pit-wall three-quarter of that car
rather than a station shot.

Motion is eased, not snapped: the aim point follows the car through a
frame-rate-independent filter, and a mode change flies from the live camera pose
over ~0.5 s (a hard cut only when the build does not expose
`core_camera.getPosition`). A station hand-off stays a deliberate cut. A screen
click flies from the driver's eye: `core_camera.getPosition()` and
`core_camera.getForward()` report the live driver camera pose, so the pull-out
starts exactly where the player was looking. A build that cannot report the pose
starts from the authored seat offset instead, so the pull-out never cuts. The
view then eases back to the wide shot.

The shot frames the chosen car through `extensions.gt3SessionFlow.followCar(token, id)`
(`nil` clears), `followNext(token)` (skips the player, wraps) and
`followLeader(token)` (the car furthest along the lap when pressed). Choosing a
target opens `trackside` without forcing a chase; `pit` releases it. A camera
click made while an apply is running is remembered, last click wins, and is
seated when the apply finishes: a garage setup reload shows "Applying setup…", holds the
click until the car respawns and seats it then (no respawn within six seconds logs a warning
and seats it anyway, because the car is back). The card footer is sticky, so "Begin rolling
start" stays reachable at 720p.

### Who drives

The garage card carries a **Who drives** group (You / AI) beside the starting
position. It is a session choice, not a build flag, and it is remembered in
`settings/gt3-session-intent.json`. With **AI drives** the player's car stays
under the governor after the green flag and takes the arcade gearbox; with **You
drive** the green flag hands it over. The AI holds the car in the formation
either way. `extensions.gt3SessionFlow.setDriverMode(token, mode)` refuses a
change outside `GARAGE_WARMUP` and while a start is being applied.

### Tyres

The garage card carries a **Tyres** group whose values belong to Kagoni's Tyre
Simulation, not to the mission: **Compound** (SS / S / M / H, KTS's
`setSlickCompoundPreset`) and **Preheat** (Quick / Soaked / Cold plus an explicit
target in °C, KTS's `preheatTyres`). Both are read from the car when the garage
opens (`getSlickCompoundPreset`), so the card and the KTS tyre menu show the
same compound. The compound is adopted from the tyre menu until the card saves
one, and only a click that actually changes it counts, so a preheat click cannot
overwrite a compound the card has not read back yet. The preheat is the garage's
own plan: it defaults to the calibrated soak (`soaked` with no explicit
temperature, fronts 120 °C) and the launch applies that, not whatever value the
panel last held. It goes to the whole field: a session condition, not a per-car
upgrade. Each control sends only its own field.

The brief pane carries an **As it sits** panel: a top-down car with its four
tyres in the compound's colour (super soft red, soft yellow, medium white, hard
blue), named beside it with the preheat as mode plus target. One set per car, so
all four corners share the tone. The Tyres group is where it changes; cold
pressures stay in their setup group rather than being repeated here.

With KTS absent the group is inert and says so. All four slick compounds keep
`profile.id == 'race'`, so the planner's peak-budget contract
(`modelCurveProfile == 'race'`) still holds for every compound; a change of tyre
*class* (for example SEMI-SLICK) is what would invalidate it.

`GT3SessionFlow` carries `tyres{available, compound, preheatMode, preheatTemp}`
and `lastRun.compound` / `lastRun.preheatMode` / `lastRun.preheatTemp`. The run
stamp is taken at `requestStart`, not at record time, because the garage reopens
in `GARAGE_WARMUP` before the finish is recorded. The personal best and the
versus-previous delta are computed within one compound only: a lap on another
compound is not compared, and the card says which compound it skipped.

### Diagnostics

While a GT3 session is live the garage footer shows a build stamp
(`GT3 HUD v4 · <date>`) and a Lua-link dot: green when payloads arrive within
1.5 s, amber while waiting for the first one, red after 3 s of silence. The dot
answers the one question that is otherwise invisible from outside the game —
whether the running UI is the build you just edited. Clicking the stamp opens a
diagnostics drawer with the last payload JSON, last engine call, measured frame
size, element id, any captured error and a *Copy* button; Escape closes it.

## Payload contract (v4)

The garage also publishes `GT3SessionFlow` (4 Hz): `phase`, `setup`, `gridSlot`,
`driverChoice` (`'human'` / `'ai'`), `intent{gridSlot, camera, driverMode,
 driverProfile}`, `lastRun`, `history`, `blockers`, `field[].state` (`moving` /
`slow` / `stopped`) and the existing readiness fields.

`lastRun` is the debrief record: `track`, `driver` (`'human'` / `'ai'`),
`gridSlot`, `gridSize`, `finishPos`, `bestLap`, `lastLap`, `fuelUsed`, `laps`,
`dnf`, `dq`, `sectors{...}` and `setup{...}`. It also carries the full
`classification[]` (`pos`, `startPos`, `no`, `name`, `status`, `bestLap`,
`fastest`, `isPlayer`, `ai`, `lap`, `reason`) and the personal-best comparison
(`personalBest`, `isPersonalBest`). Finishers are ordered by total time; cars
still running follow, ordered by lap then lap fraction, with `pos` unset. A
crash or rollover is a `DNF`, never a DSQ: `dq` is only set from an explicit
race-state flag. `history` keeps the previous 12 runs' track, driver, best lap
and fuel, and is what the garage uses for the personal best and the
versus-previous line. Both are optional in older saves.


Produced by `lua/ge/extensions/gt3RaceControl.lua` and broadcast with
`guihooks.trigger('GT3RaceState', payload)` at 10 Hz.

```lua
{
  version = 4,
  session = {
    track, series, name,        -- strings
    lap, laps,                  -- leader's lap and the race distance
    sessionTime,                -- seconds of race clock
    state,                      -- 'grid' | 'racing' | 'finished'
    cars, nodeCount, sectorCount,
    sectorFracs = {0, 1/3, 2/3} -- sector boundaries as lap fractions
  },
  playerId,
  standings = {                 -- sorted, one entry per car
    { id, pos, no, name, isPlayer,
      gap, interval,            -- seconds to leader / to the car ahead
      lap, lapFrac, node,
      lastLap, bestLap, bestLapNo, lastLapNo, sectors = {s1,s2,s3}, sectorBest,
      sectorCrossing = {lap, sector, time, previousBest, at},
      blueFlag, inPit,
      lapElapsed, lapFrac,                 -- seconds into lap / 0..1
      referenceTrace, referenceLapTime, referenceLapNo } -- player only; fastest-lap trace
  },
  fastestLap = { id, no, name, time, lap },
  flags = { session = 'green' | 'yellow' | 'red' | 'cheq', ['local'] = bool, sector, text },
  player = { id, pos, lap, lastLap, bestLap, interval, gapLeader,
             lapElapsed, lapFrac,
             referenceTrace, referenceLapTime, referenceLapNo,
             draft = { state, gap, level } },
  events = { { t, type, text } },   -- newest last
  vehicles = { ... }                -- AI pilot telemetry for GT3Pilot
}
```

**Apps must not mutate the payload.** `guihooks` broadcasts a single object to
every listener, so each app copies the row objects it wants to annotate
(`normField` does this). Mutating them in place makes panels overwrite each
other's text — that bug existed in v3 and is fixed here.

**Reference trace (live delta).** `referenceTrace` is `{ { f=0..1, t=seconds }, ... }`
sampled every 0.5 s on the current lap; the appended final `{f=1, t=lapTime}`
closes it. When a lap becomes the player's `bestLap`, that trace is copied to
`referenceTrace` and `referenceLapTime` / `referenceLapNo` are set. The UI
interpolates `referenceTrace` at `lapFrac`, computes `lapElapsed - referenceTime`,
and shows it only once `lapElapsed >= ~3 s`. Per-sector delta uses `sectorBest`
even before a full reference exists.

**Gap precision.** Every gap uses `fmtGap`: `m:ss.s` once `>=60 s`, one
decimal (`x.x`, signed per app) once `>=1 s`, three decimals below `1 s`. Lap
*deficit* in laps is `NL`, not seconds. Lap *times* keep `m:ss.mmm`.

**Local yellow.** `flags.local=true` + `flags.sector=<1..3>` (published by
`gt3RaceControl.lua`; `flags.session='yellow'`). `GT3Timing` shows
`LOCAL YELLOW · S<n>`, `GT3Leaderboard` shows a striped `YELLOW S<n>` pill,
`GT3TrackMap` highlights that sector range on the lap bar + `YELLOW S<n>`.

Because rows are copies, transient decoration (the 40 s position arrow, the row
flash) cannot live on the row: it is kept per car id in `deltaState` /
`flashState` with an expiry and re-applied to every new copy. Storing it on the
row made the arrow appear for a single frame.

## Visual states

- **Pit / blue flag** — `standings[].inPit` and `blueFlag` add compact `PIT`
  (amber) and `BLUE` (blue) tags to the leaderboard, tower and relative rows.
  The player row switches them to dark chips so they stay legible on orange.
  Screen wipes for blue flags are rendered as non-intrusive 44 px top-center
  notification badges instead of center-screen horizon blocks, leaving the apex
  and braking markers completely clear.
- **Race start & intro** — the full-screen blackout and giant sweeping panels have
  been eliminated so the starting grid, opponent cars, and countdown lights
  remain 100% visible. A sleek 32 px broadcast header pill displays race metadata
  at top-center and glides away automatically.
- **Position changes** — the relative panel flashes the player row for 1.2 s and
  keeps the gain/loss arrow for 6 s; timing keeps its arrow for 8 s and the
  leaderboard/tower for 40 s. All of these are cosmetic; a missing position just
  suppresses the arrow.
- **Flags and laps** — the timing strip shows the current flag (green/yellow/red/
  chequered) and lap counter. The live dot switches colour with the flag, and the
  ticker falls back to a flag-appropriate idle line.
- **Sector pace** — S1–S3 use amber for a personal best and purple when the completed sector beats the field reference.
- **Fuel** — the relative and cluster panels turn fuel amber at 15 % and red at
  7 %; the cluster also draws the remaining percentage under the readout. Values
  come only from `electrics.fuelVolume` / `fuelCapacity`.
- **Clean air** — when `player.draft` is absent the draft meter shows a full
  `CLEAN AIR` strip; it does not disappear or show a stale target.
- **Ticker hold** — a real race-control message keeps a 7 s hold bar on screen;
  the idle line has no bar.
- **Track map** — the start line is marked with an orange tick, and the footer
  shows the player's position/total plus gap to the leader (or `LEADER`).

The timing panel calculates its own sorted position index and uses the supplied
adjacent-car `interval` for the ahead/behind gaps. Separate estimates of gap to
the leader do not necessarily add up, especially while the cars change speed.

Pilot eligibility uses `aiControlled`, independently of `isPlayer`: the supplied
third car remains the timing reference and is also selectable when AI drives it.
The configured player start slot reserves its roster identity; extra supplied
cars receive a distinct display name and number instead of wrapping the group.

Native AI publishes a small read-only `getPilotTelemetry()` snapshot with applied
`actuator.throttle/brake/steering`, attachment state, planned speed, lateral G,
body slip and the actual tactical mode. The bridge requests these asynchronously
and expires them after one second even when standings keep arriving. Replies
are bound to both their request and mission generation, so delayed controls
cannot appear fresh after a timeout or race restart. Missing grip utilization
stays unavailable; planned speed is not labelled as an apex-speed prediction.

`node tools/test_gt3_hud.js` exercises the installed split apps, including
listener-order independence, pit/blue tags, flag/lap state, sector pace,
position changes, the clean-air draft state, fuel warnings and the ticker hold.
`node tools/test_gt3_race_ui.js` covers the combined HUD payload contract.

**Cost.** A 14-car v4 broadcast plus the Angular digest measured **0.13 ms per
frame** in the CEF harness (60 iterations, 1920x1080, 2026-12-03). Keep this
number current when payload fields are added.

**One command.** `python tools/run_checks.py` runs the Lua structure check, every
Python and Node check, `node --check` on every app, plus `tools/layout_check.py`
(paint order / click-through guard) and `tools/test_gt3_flow_sequences.py`
(restart and early-enter guard).
`python tools/test_gt3_player_identity.py` exercises roster identity, the real
Lua publisher, asynchronous expiry/restarts, and the native observer's read-only
contract.

## Data sources

- **Positions / laps / gaps** — mission progress tracker
  (`lua/common/gt3/raceProgress.lua`), sampled per frame by `updateRacecraft`.
- **Lap and sector times** — `C:recordTiming()` in the mission script, new in
  v4. A lap is timed between finish-line crossings of the same tracker used for
  positions; sectors are equal thirds of the lap. Laps shorter than 30 s or
  longer than 30 min are discarded (teleport / recovery), and a backwards jump
  rebases the lap silently.
- **Interval ("Int")** — time for the following car to cover the gap in metres
  at its current ground speed, capped at 999 s.
- **Driver aids / fuel / speed / RPM** — `StreamsManager` (`electrics`,
  `engineInfo`). `gt3PitLimiter.lua` now publishes `electrics.values.gt3PitLimiter`
  so the HUD can show the limiter state.
- **Race Control & Flags (v4.1)**:
  - `session.finishTime` (player finish time), `session.finished`, `session.green`, `session.aiMode`.
  - `player.aiControlled`, `player.finished`, `player.totalTime`.
  - `standings[].aiControlled`, `standings[].finished`, `standings[].totalTime`.
  - `flags.session` (`green` / `yellow` / `cheq`), `flags.local`, `flags.text`, `flags.sector` (1..3).
  - `events[].key` (stable deduplication key), `events[].lap`.
  - **Local Yellow State Machine**: A stopped car (speed < 8 km/h for 3 s continuously, raceTime > 15 s, active racing) triggers a local yellow flag with sector identification and keyed event `yellow:<carId>:<stopEpisode>`. Clears 5 s after all watched cars exceed 15 km/h.
  - **Flag Preemption**: Flag changes immediately preempt the 7 s ticker message hold; idle ticker reflects the active flag state.
  - **Pilot Polling**: GE bridge limits pilot telemetry requests to focused car + immediate neighbours (max 3 cars/s) and skips inactive/finished sessions.
- **Not available**: air/tarmac temperature, tyre compound, brake and tyre
  temperatures (BeamNG exposes those only through the stock thermal apps, which
  the layout keeps), DRS / push-to-pass (the car does not have them). The HUD
  never invents these values.

## Preview harness

The apps can be rendered outside the game against the real `app.html` files:

```powershell
node tools/ui/serve-harness.js 8791
# then open
#   http://127.0.0.1:8791/docs/mockups/apps_harness/index.html        full suite
#   http://127.0.0.1:8791/docs/mockups/apps_harness/events.html?hold=1  wipes + finish card
#   http://127.0.0.1:8791/docs/mockups/apps_harness/pilot.html        AI pilot drawer
#   http://127.0.0.1:8791/docs/mockups/apps_harness/garage.html       garage card + camera rail
```

`garage.html` feeds `GT3SessionFlow` at 4 Hz from `garage-demo.js` and turns the
rail's engine calls back into local state, so the six camera modes, the target
chips, the framing angles and the preview strip can be exercised without the
game. Flags: `?notready=1` (car still settling), `?frame=1` (detail camera, angle
3), `?trackside=1`, `?preview=1` (fullscreen camera preview) and `?h=720` (the
1280x720 HUD layout, used to check the rail and the sticky card footer).

Open `index.html?radio=1` to preview the Crew Chief call and its eight-second collapse.

`docs/mockups/apps_harness/demo.js` broadcasts a simulated 14-car v4 feed at
10 Hz, including lap/sector times, position changes and an electrics stream.
Screenshots used during development:

- `docs/mockups/apps_harness/preview_full.png` — full suite at 1920x1080
- `docs/mockups/apps_harness/_events_wipe.png` — position wipe
- `docs/mockups/apps_harness/_events_finish.png` — finish card + fastest-lap wipe

Checks that run without the game:

```powershell
node tools/ui/lua-balance.js lua/ge/extensions/gt3RaceControl.lua `
  gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua
Get-ChildItem ui/modules/apps -Recurse -Filter app.js | ForEach-Object { node --check $_.FullName }
```

## In-game checklist

1. Load the Nordschleife GT3 mission, check the layout applies (tower/timing/
   leaderboard/relative/cluster/ticker visible).
2. After one full lap, `LAST` and `BEST` fill in; `S1-S3` fill as sectors are
   crossed. A reset should not record a bogus lap.
3. Overtake the car ahead: the relative row flashes, timing shows an 8 s arrow,
   tower/leaderboard keep a 40 s arrow, and the position wipe fires once.
4. Change ABS/TC/map on the wheel: the relative and cluster chips update.
5. Toggle the pit limiter: the relative panel and cluster switch from `PIT OFF` to `PIT ON`.
6. Pit or receive a blue flag: `PIT` / `BLUE` tags appear on that car's row.
7. Cross the line for the last lap: final-lap wipe and ticker message.
8. Run fuel below 15 %: the fuel readout turns amber, then red below 7 %; the
   cluster percentage bar follows.


### Continuous-session controls

The garage remembers your setup, grid slot, camera, driver choice, and HUD profile. Choose Driver HUD for the compact instrument layout or Broadcast HUD for the full field view. The **GT3: Toggle Driver HUD** binding also switches profiles. Warm-up lists moving, slow, and stopped cars and does not gate Start Race.

During rollout the session feed exposes the current driver, camera restore, and numbered grid blockers. The finish card returns to the garage after 12 seconds or on dismissal. Last run shows the grid-to-finish result, best lap, measured fuel use, and sector gaps to the field best.

## See also

- [`UI_CRUCIBLE_NOTES.md`](UI_CRUCIBLE_NOTES.md) — teardown of the BeamNG.crucible 0.40+
  Vue UI (full-screen route, controller layer, results board, match card) and which
  pieces fit this mod.
