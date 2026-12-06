# GT3 HUD troubleshooting

Known failure modes with the symptom, the actual cause and where to look. All of
these have been hit at least once while building the suite, so check here before
reworking the code.

---

## 1. Garage buttons do nothing — Trackside / Native tuning cannot be clicked

**Symptom.** The garage card renders and looks correct, but clicking *Trackside*
or *Native tuning* does nothing at all: no camera change, no menu, and nothing in
`beamng.log`.

**Cause.** The race HUD is not one app. It is a set of separate BeamNG apps, each
in its own app slot, stacked over the full-screen `GT3RaceEvents` overlay. The
race panels are hidden during the garage with `visibility: hidden`, but a hidden
slot keeps its layout box and still receives pointer events, so it swallows the
click before the button underneath ever sees it. In the packaged layout the
timing slot sits exactly over the camera buttons and the crew-chief/damage slots
sit over the card footer.

**Fix / defence.** Two independent defences are in place, keep both:

1. `gt3RaceEvents` is the **last** entry in every layout's `apps` array, so its
   full-screen overlay paints above the panels and wins the hit test.
2. `ui/modules/apps/GT3RaceEvents/session.css` sets `pointer-events: none` on
   `[id^="bng-app-slot_"]` while the garage or rolling-start view owns the screen
   (`.gt3-garage-preview` / `.gt3-formation-preview` on `body`), keeping only the
   events app interactive.

**Where to look.** Run `python tools/layout_check.py`. It parses all three
mission layouts, prints every overlapping pair in paint order and exits non-zero
if `gt3RaceEvents` is not last or if a slot overlapping the garage card or camera
regions is stacked above it.

---

## 2. Stale UI after an edit

**Symptom.** The Lua behaves like the new version but the garage looks like the
old one, or a button carries an old label.

**Cause.** CEF caches app templates and JavaScript.

**Fix.** `GT3RaceEvents` cache-busts its `templateUrl` and `session.css` with a
build stamp (`GT3_EVENTS_STAMP` in `ui/modules/apps/GT3RaceEvents/app.js`);
reload the scenario or use *Reload UI* so the app is fetched again.

**Where to look.** The garage footer shows the build stamp and a Lua-link dot:

- green — payloads are arriving,
- amber — waiting for the first payload,
- red — silent for more than 3 s.

Click the stamp for the diagnostics drawer: last payload JSON, last engine call,
measured frame size, element id and any captured error, with a *Copy* button.

---

## 3. Trackside camera does not move

**Symptom.** Clicking *Trackside* changes nothing, or the camera stays at the
parked car's orbit view.

**Cause.** `core_camera.setPosRot()` only moves the **global free camera**. If
the free camera never engaged, moving it is a silent no-op. A second trap is the
warm-up field being parked, which used to make the framing code return early.

**Fix.** `gt3SessionFlow` switches with `commands.setFreeCamera()` (fallback
`core_camera.setByName(0, 'free')`), frames the player's own car when nothing is
moving, retries the switch a few times and then logs
`Trackside camera did not engage; the vehicle camera is still active` instead of
failing quietly.

**Where to look.** `beamng.log` lines tagged `GT3-Session`
(`camera pit box`, `camera drone (FPV Cam)`, `Trackside camera did not engage`).
`extensions.gt3SessionFlow.dumpLog()` writes the in-memory ring buffer of the
last 200 session lines to `settings/gt3-session-log.txt`.

---

## 4. Native tuning does nothing

**Symptom.** The button clicks but no menu appears.

**Cause.** The tuning page is owned by `ui_router`; a route name that does not
exist in this game build leaves the click with nowhere to go.

**Fix.** `M.openTuning` tries `menu.vehicleconfig.tuning`, then falls back to
`menu.vehicleconfig`, and only shows a message if both fail.

**Where to look.** `beamng.log` for `native tuning -> <route>`, which names the
route that actually opened.

---

## 5. Camera modes

| Button | Mode | Notes |
| --- | --- | --- |
| Pit box | `orbit` (game camera) | Parked view of the car in its box. |
| Trackside | global free camera | Framed 11 m behind, 3 m to the side, 6 m up; follows the fastest moving car once the field is running. |
| Drone | `chaseDrone` | The **external `fpv_cam_drone` mod**'s FPV camera mode. The mod must be installed and enabled; otherwise the button logs `camera drone unavailable` and leaves the current view alone. |

Inside the drone camera the controls belong to that mod: `C` cycles the vehicle
cameras until *FPV Cam* is active, `Alt+F` toggles manual FPV / auto chase, and
the full key list is in that mod's `README.md`.

---

## 6. One command to check everything

```bash
python tools/run_checks.py
```

Runs Lua structure checks, every Python check, every Node check, `node --check`
on each `ui/modules/apps/*/app.js`, plus `tools/layout_check.py` and
`tools/test_gt3_flow_sequences.py`, printing one PASS/FAIL line per check and a
summary. Exit code 1 means something regressed.


### Rolling-start blockers

**Retry rollout** repositions the field in the current mission with the same setup, driver and grid slot. The first failure gets one automatic retry. The gantry names the blocked slot and the problem when that attempt also fails. Use **Restart session** for a garage that cannot initialize the route or vehicles.

## 7. Garage never appears after loading the mission

**Symptom.** You load into the garage (car parked, pit camera) but the HUD is
empty: no GT3 Garage card, no build stamp, no race apps at all.

**Cause.** `gt3RaceControl` applies the HUD layout by name through
`ui_appLayouts.setUsedLayout`. BeamNG registers a layout by the `"type"` field
*inside* the file, not by the file name. `aiRaceMissionDriver.uilayout.json` was
copied from the compact layout and kept `"type": "aiRaceMissionCompact"`, so no
layout named `aiRaceMissionDriver` existed: every apply logged
`appLayouts.setUsedLayout: layout not found: aiRaceMissionDriver` and the HUD
was left without apps. Driver profile is on by default, so this hit every fresh
mission load.

**Fix.** The driver layout now declares its own type, and the apply line logs
the layout that actually took. `tools/layout_check.py` fails when a layout's
`type` does not match its file name or when two layouts declare the same type.

**Where to look.** `beamng.log`: `broadcast layout apply (…): true now …` must
name the layout you expect; `layout not found` means the `type` field is wrong.
The garage footer dot (see §2) separates payload problems from layout problems.
Payloads themselves can only go missing if a `settings/*.json` record is
unreadable: those reads and the fuel write go through `readJson`/`pcall`, so a
missing or corrupt record is just a default.

## 8. Setup interrupted — "Grid participant is outside the starting grid"

**Symptom.** The garage reads *Setup interrupted* and its footer names a car and
a distance: `Grid participant is outside the starting grid: 80067 (1366 m from
the start line)`.

**Cause.** `core_multiSpawn` parks a fresh racer group on a staging line near
Doettinger Hoehe, then the game's start-position pass moves each car onto the
mission's grid. The map only carries five racer start objects, so any grid
larger than five leaves the extra racers on that staging line a lap away, and
the warm-up guard refuses to launch them from there.

**Fix.** `script.lua` seats the racers the level did not place on their
`Racer Start N` slot (`C:seatGridSlots`) before the guard runs, using the same
`map.safeTeleport` as the restart path and only moving a car that is more than
five metres off its slot. `tools/test_gt3_grid_size.py` fails when a racer has
no named slot with a position and rotation, and `tools/test_native_governor.py`
covers the seating itself.

**Where to look.** `beamng.log`: `Seated N racers the level left at the spawn
staging line.` confirms the repair; a guard failure after that means the slot
file and the roster disagree.

## 9. No Scintilla GT3 entry in another PC's AI Race list

**Symptom.** The mission runs on the machine it was built on, but a second PC
does not offer it.

**What the game requires (read from its own code, not assumed).** In
`missions.lua`:

* `getFileBasedMissionDirs()` scans `/gameplay/missions/` for `info.json`. The
  mission is the directory `/gameplay/missions/<level>/<missionType>/<folder>/`
  that contains one.
* `getLevelFromMissionId()` takes the part before the first slash as the level
  and compares it case-insensitively against `core_levels.getList()`. A mission
  whose level is not installed is dropped, and the log says
  `Mission '<level>/<type>/<folder>' has level '<level>', which is not a known
  level`.
* `gameplaySelector/tileGenerators/missionTiles.lua` turns every loaded mission
  into a selector tile with no per-type allowlist, so once a mission survives
  those two checks it is offered in the picker.

Nothing else gates the entry: `prefabActive`, `camPathActive`, a thumbnail, the
camPath files and the prefab are all optional, and the official `aiRace` missions
use the same `info.json` keys this mission does.

**Cause on a second PC.** Either the level `levels/Gheo_Nordschleife_2026` is not
installed (most common: the AI Race list is built per level, so there is nowhere
for the mission to appear), or the mission folder is not in any mounted mod.

**Fix.** Install the level and this mod, then confirm with
`python tools/check_install.py <mods folder> --game <install folder>`: it prints
each installed mod, the levels it carries, whether
`gheo_nordschleife_2026/aiRace/001-Scintilla` is present and kept, and the grid
parts that resolve. It exits 1 when the game would not build the entry.

**Where to look.** `beamng.log`: one `mountEntry -- …` line per mounted mod (zip
paths carry a mod id, `mods/unpacked` folders show an empty one), then
`Found N file-based missions.`; a dropped mission is named in the warning quoted
above. `scripts/modScript.lua` loading `gt3RaceControl` at startup proves this
mod mounted at all.

## 10. Game crashes while the level loads — out of memory

**Symptom.** Clicking the race drops to desktop while the loading bar is up.

**Cause.** Not Lua. The log ends with Windows running out of commit charge:

```
mimalloc: warning: cannot commit OS memory (error: 1455 (0x5AF), …)
E|memory| FATAL MEMORY ERROR: Not enough memory available to satisfy the request
E|Crashreport| *** A crash has happened in C++ code on main thread …
```

`error 1455` is `ERROR_COMMITMENT_LIMIT`: RAM plus pagefile is used up loading the
~1.7 GB Nordschleife level. A 16 GB machine with an 8 GB GPU sits right at that
ceiling, and any other application open at the time pushes it over.

**Fix.** Set a system-managed pagefile on an SSD (24 GB is ample), close the
browser and other heavy applications before loading the level, and lower Texture
Quality before starting the race. The fatal lands ~11 s into the level load, before
any car is spawned, so the level's assets are what fills the commit charge; whether
the mod's content adds to it has not been measured.

**Where to look.** The `mimalloc` warnings start about a second before the fatal
line; if the log instead ends in a Lua error naming a file, it is a code fault and
belongs in §8 or §9.

## 11. The race is still not in the AI Race list — read the gate report

**Where the race actually lives.** BeamNG does not have a top-level "AI Races"
menu. The gameplay selector builds one tile per accepted mission
(`lua/ge/extensions/ui/gameplaySelector/tileGenerators/missionTiles.lua`), gives
it `system = "challenges"` and `type = _tr("bigMap.missionLabels.aiRace")`, and the
selector groups by system and then by type
(`lua/ge/extensions/ui/gameplaySelector/tileClustering.lua`). So the path is
**Play > Challenges > AI Race > Nürburgring Nordschleife 2026 > Scintilla GT3
Races**, and there is no separate list to add it to. If a mission also sets
`isAvailableAsScenario`, `scenario_scenariosLoader` adds a second entry under
**Scenarios**, which is the entry a player is likely to click by mistake.

**Gate report.** `lua/ge/extensions/gt3RaceDiag.lua` runs in the player's game and
logs every gate the game applies before the mission is offered. It is read-only
and logs at most four lines per session:

```
I|GT3-Diag| info.json on disk=true, mission in list=true (550 missions), level resolves=true, data loads=true, tile input=true, visible=true, startable=true
I|GT3-Diag| installed level name='Gheo_Nordschleife_2026', mission startTrigger.level='gheo_nordschleife_2026'
I|GT3-Diag| mission name='Scintilla GT3 Races', type='aiRace', isAvailableAsScenario=true
I|GT3-Diag| verdict: the mission is listed and visible: it is the "AI Race" tile under Play > Challenges
```

Each field maps to the code that can reject the mission:

| Field | Rejected by | Meaning |
|---|---|---|
| `info.json on disk` | mod mount / VFS index | The package does not expose `gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/info.json`. |
| `mission in list` | `missions.getFileBasedMissionDirs()` | The scan of `/gameplay/missions/` did not see the file, or `getLevelFromMissionId()` dropped it (that drop also prints `has level '…', which is not a known level`). |
| `level resolves` | `core_levels.getList()` | The map mod is missing or was not rescanned after install. Level names are compared case-insensitively, so `Gheo_Nordschleife_2026` and `gheo_nordschleife_2026` both match. |
| `data loads` | `missions.getMissionById()` / `constructMissionFromFileData()` | The constructor failed; the reason is an earlier `E|GELua.` line in the same log. |
| `tile input` | `missions.getFilesData(true)` | The mission data loads but never reaches the tile generator, so no tile can be built. |
| `visible` / `startable` | `gameplay_missions_unlocks` | `careerSetup.showInFreeroam` is false, or `visibleCondition`/`startCondition` do not evaluate true. |

The verdict line names the failing gate, so the next message can be the log line
instead of another guess. `tools/check_install.py` answers the same questions
statically from a mods folder, but it cannot see what the running game actually
mounted.
