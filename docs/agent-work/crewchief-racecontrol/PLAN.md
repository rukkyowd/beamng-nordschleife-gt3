# Crew Chief + Race Control overhaul — plan and contracts

Status: executing (2026-11-16)
Owner: orchestrator; implementation split across disjoint subagents.
Backup: `docs/agent-work/crewchief-racecontrol/backup_20261116_234515/`

## Why

The radio and the race-control HUD both work mechanically, but the experience is
bad in the actual race:

* exact gaps, lap times, laps and fuel percentages are replaced by generic
  canned phrases, or dropped entirely;
* every Lua call has the same priority, so a setup acknowledgement or hazard can
  cut a race-control call, and two calls can talk over each other;
* the high-G gate suppresses almost all tactical radio on the Nordschleife;
* one deferred slot means a second gated call silently deletes the first;
* audio ducking can permanently change channel volumes;
* all driver coaching and spotter traffic keeps firing while `ALL_AI_MODE=true`
  (pace testing), where nobody is driving;
* the HUD never shows yellow flags, the finish card has no finish time, the
  ticker can hold an old message through a flag change, and the publisher asks
  every AI car for telemetry every second.

Mode must be **automatic but overridable**: when the player car is AI-controlled
(pace testing), the radio becomes a race-control feed; when the player is
driving, full driver coaching returns. A visible `AUTO / DRIVER / PACE` control
belongs in the Crew Chief HUD and the choice is persisted.

## Non-goals

* No new car, mission, audio pack or voice lines.
* No rewrite of the mission script.
* No changes to the AI driving code or racecraft tuning.
* No new external dependencies.

## Shared contracts

These are the only cross-workstream interfaces. Implement exactly.

### 1. Lua radio API (`lua/ge/extensions/gt3CrewChief.lua`)

```lua
function M.play(idsCsv, gapMs, priority, bypassGate)
```

* `priority`: number 0..100, default `0`. A boolean third argument is the old
  `bypassGCheck` flag and is translated to `priority=100, bypassGate=true`.
* `bypassGate`: boolean; skips the high-G deferral.
* Priority constants exposed as `M.PRIORITY`:

| name | value | used by |
| --- | --- | --- |
| traffic | 30 | gap behind, defending, slipstream |
| battle | 40 | clean air, battle trend |
| pace | 50 | position, lap, lap time, fastest, sector |
| strategy | 60 | fuel |
| telemetry | 70 | tyre/brake temperature, damage |
| reliability | 80 | water temp / engine |
| start | 90 | green flag |
| finish | 95 | chequered |
| safety | 100 | blue flag, puncture, spotter, hazard |

Behaviour:

* Queue entries carry `priority`. The queue is ordered by priority descending,
  then arrival order (stable).
* While a clip is playing, a new call may preempt only when
  `priority >= 100` **or** `priority >= playing.priority + 15`. Preemption
  stops the current clip and drops queued calls below the new priority.
  Otherwise the new call is queued.
* Identical remaining sequences within `DEDUPE_MS` are still dropped.
* `MAX_QUEUE` stays 24. When full, drop the lowest-priority tail, not the newest.
* `M.play` returns accepted duration in ms, as today.

### 2. Driving mode

```lua
M.setDrivingMode(mode)   -- 'auto' | 'driver' | 'broadcast'; returns effective mode
M.getDrivingMode()       -- 'driver' | 'broadcast'
```

* `auto` is the default and resolves from `GT3RaceControl`'s payload-driven hint
  pushed by the UI (`setDrivingMode('broadcast')` when the player row is
  `aiControlled`).
* Effective `broadcast` disables autonomous driving chatter only:
  `updateSpotter`, hazard/landmark radar, ghost-delta coaching, setup-change
  acknowledgements and spin/incident recovery. Race-control calls coming from
  the UI, `queryRadio` and manual test calls still play.
* `emitStatus` includes `mode`.

### 3. Race-state payload additions (`lua/ge/extensions/gt3RaceControl.lua`)

All additive; existing consumers keep working.

```text
session.finishTime     number|nil   player's own finish time
session.finished       boolean      session state == finished
session.green          boolean      session state == racing
session.aiMode         boolean      player car is AI-controlled
player.aiControlled    boolean
player.finished        boolean
player.totalTime       number|nil
standings[].aiControlled boolean
standings[].finished   boolean
standings[].totalTime  number|nil
events[].key           string       stable dedupe id (same key as seenEvents)
events[].lap           number|nil
```

Flags:

```text
flags.session  'green' | 'yellow' | 'cheq'
flags.local    true when yellow comes from an on-track stopped car
flags.text     'CAR #12 STOPPED · SECTOR 2'
flags.sector   1..3
```

A car is "stopped" when the race is active, race time > 15 s, the car is not
finished and `speed < 8 km/h` for at least 3 s. Clear yellow 5 s after the last
stopped car moves. Emit one `yellow` event on entry and one `green` event on
clear.

### 4. UI radio ↔ Lua

`IntercomPlayer.play(u)` appends the numeric priority only when defined:

```js
gt3CrewChief.play('phrase.green,num.1', 70, 50)
```

Direct calls without `u.priority` keep the old 2-argument shape, so old tests
and console commands remain valid. `u.bypassGate === true` appends `, true` as
the 4th argument.

## Workstreams

### A — Lua radio engine (owner: `lua/ge/extensions/gt3CrewChief.lua`)

1. Replace `fuseClips` with a conservative `normalizeClips`:
   * never return `{}` for a resolvable sequence;
   * keep `word.gap word.ahead|behind num.*` and `num.point` **exactly**;
   * keep `phrase.lapTime …` and the optional trailing `phrase.yourBest`;
   * keep `word.lap num.X word.of num.Y` exactly (no `phrase.lapSolid`);
   * keep `word.fuel word.down word.to … word.percent` exactly;
   * keep position atoms exactly; use `phrase.pN` only for 1..10 when the input
     is exactly `word.position,num.N`, otherwise keep the atoms;
   * remove the blanket `word.*`/`num.*` rejection;
   * drop the silent TC/ABS/map suppression (UI no longer emits those calls).
2. Priority-aware queue and preemption per contract.
3. Gate: raise thresholds to `gLat > 1.45` or `gLong < -1.15`; release below
   `0.95` / `-0.45` for 300 ms. Gate only `priority < 80` and non-urgent.
   Keep up to 4 deferred calls; release when the gate opens **or** after 2.5 s
   (whichever first), so nothing is silently lost.
4. Ducking: only duck channels whose original volume can be read (registry or
   `Engine.Audio.getChannelVolume`); restore only those. Never restore 1.0 to a
   channel whose original is unknown.
5. Mode support: `setDrivingMode`, `getDrivingMode`, status field; suppress
   autonomous driver coaching in broadcast mode.
6. Pass priority in every internal `M.play` call (spotter/hazard = 100,
   recovery = 100, intel = 30, setup ack = 50, query = 50).
7. Add `tools/test_gt3_crewchief_lua.js` (new, owned by A): source-level contract
   checks for the 4-argument signature, priority queue presence, exact-number
   normalisation (no `phrase.gapAhead3s` / `phrase.lapSolid` / `phrase.fuelTight`
   substitution), mode API, and ducking guard. It is a guardrail, not a Lua
   interpreter.

Acceptance: `node tools/check_lua_syntax.js lua/ge/extensions/gt3CrewChief.lua`
passes, new test passes, no other files edited.

### B — UI radio (owner: `ui/modules/apps/GT3CrewChief/app.js`, `app.html`,
`tools/test_gt3_crewchief.js`, `tools/test_gt3_crewchief_intercom.js`)

1. `buildContext` adds:
   * `broadcast` — true when the persisted override is `broadcast`, or when
     override is `auto` and the player row/`session.aiMode` says AI-controlled;
   * `modeOverride` — `auto|driver|broadcast`.
   Read `state.session.aiMode`, `state.player.aiControlled`,
   `state.standings[playerId].aiControlled`, and `state.vehicles` as fallbacks.
2. Director:
   * add `mode: 'driver'` to driver-only calls (fuel, telemetry, battle,
     traffic, sector delta, cold tyres, blue flag, damage, engine temp, start
     tyres, aids);
   * `scan` skips driver-only calls when `ctx.broadcast`;
   * queue entries keep `mode` and `prune` drops driver-only calls when the
     mode flips to broadcast;
   * raise `maxPer10s` to 8 and keep safety/reliability unthrottled.
3. Persist the mode in `localStorage` key `gt3.crewchief.mode`
   (`auto` default). When the effective mode changes, call
   `extensions.gt3CrewChief.setDrivingMode('driver'|'broadcast')` once.
4. HUD: add a `MODE` button/chip (AUTO / DRIVER / PACE) in `app.html`, with
   `scope.cycleMode()`. Show `PACE` in the status line while broadcast. Do not
   grow the 260x68 design box.
5. `IntercomPlayer.play` forwards `priority`/`bypassGate` per contract.
6. Mute: UI toggle uses 60 s (not 180), and the label follows the actual
   duration; keybind stays 20 s.
7. Update tests:
   * `test_gt3_crewchief.js`: broadcast detection, driver-only call filtering,
     exact gap/lap clips remain exact, mode persistence;
   * `test_gt3_crewchief_intercom.js`: priority is forwarded, legacy 2-arg
     call still emitted when no priority.

Acceptance: both tests plus `node --check ui/modules/apps/GT3CrewChief/app.js`
pass.

### C — Race Control payload (owner: `lua/ge/extensions/gt3RaceControl.lua`,
new `tools/test_gt3_racecontrol_lua.js`)

1. Add every payload/flags field in the shared contract.
2. Yellow-flag state machine for stopped cars with hysteresis and events.
3. Add stable `key` (and `lap`) to events; keep `t`.
4. Finish time: `session.finishTime = playerV.totalTime or (finished and raceTime)`;
   expose `player.totalTime`/`finished`.
5. Pilot polling: request only the focused car + immediate neighbours (max 3)
   per second, not every AI car every second. Skip finished sessions. Wrap
   `queueLuaCommand` in `pcall`.
6. Clean up the duplicate `bridgePrev` declaration and stale comments.
7. New test: source-level checks for the payload fields, stopped-car yellow
   logic, request cap and finish time. Add a JS mirror of the stopped-car
   decision only if it stays small and readable.

Acceptance: `node tools/check_lua_syntax.js lua/ge/extensions/gt3RaceControl.lua`
and the new test pass.

### D — Race-control HUD (owner: `ui/modules/apps/GT3Ticker/app.js`,
`ui/modules/apps/GT3RaceEvents/app.js`, `ui/modules/apps/GT3RaceControl/app.js`,
`tools/test_gt3_hud.js`, `tools/test_gt3_race_ui.js`)

1. Ticker:
   * flags preempt normal messages instead of waiting behind a 7 s hold;
   * after the hold expires, the idle line reflects the current flag
     (`YELLOW / RED / GREEN / SESSION COMPLETE`);
   * dedupe by `events[].key` when present;
   * show yellow/red correctly from `flags.session`.
2. Race Events:
   * do not wipe `green` on the first payload unless a previous flag existed;
   * use `session.finishTime` first, then `player.totalTime`, then
     `sessionTime`;
   * only show the finish card once per session and clear it on restart;
   * blue-flag wipe must not fire for the leader.
3. Combined `GT3RaceControl`:
   * ticker auto-clears to the current flag / status after 9 s;
   * finish card uses the new finish fields;
   * keep the existing layout and payload tolerance.
4. Tests: extend `test_gt3_hud.js` / `test_gt3_race_ui.js` for ticker hold and
   flag preemption, yellow flag text, finish-time preference, and no blue wipe
   for P1. Keep all existing assertions passing.

Acceptance: both tests pass and `node --check` passes for each edited app.

## Integration checklist (orchestrator, after A–D return)

1. Review diffs against the backup; reject unrelated churn.
2. Check contract compatibility: A's `play` signature ↔ B's call; C's payload
   ↔ B's broadcast detection and D's HUD.
3. Run:
   `node tools/test_gt3_crewchief.js`,
   `node tools/test_gt3_crewchief_intercom.js`,
   `node tools/test_gt3_crewchief_directive.js`,
   `node tools/test_gt3_crewchief_lua.js`,
   `node tools/test_gt3_racecontrol_lua.js`,
   `node tools/test_gt3_hud.js`,
   `node tools/test_gt3_race_ui.js`,
   `node tools/check_lua_syntax.js lua/ge/extensions/gt3CrewChief.lua lua/ge/extensions/gt3RaceControl.lua`.
4. Update `docs/CREWCHIEF.md`, `docs/STATE.md`, `docs/UI.md` to match the new
   behaviour (exact numbers, mode, flags, finish time, polling).
5. Record the final result in `docs/agent-work/crewchief-racecontrol/RESULT.md`.
