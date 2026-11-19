# GT3 Crew Chief — radio voice pack

An audio-only UI app that turns the existing `GT3RaceState` broadcast into a
race-engineer radio: priority-ordered calls, a radio-filtered voice, and a
"clear, no coaching" mute. It adds no Lua to the mission or AI path.

```text
guihooks 'GT3RaceState' (10 Hz) ─┐
streams.electrics ───────────────┼─> buildContext ─> Director ─> phrasebook ─> Player
streams.damage ──────────────────┘                   (priority,     (clip ids)      │
                                                      cooldowns,                    │
                                                      re-validation)                ▼
                                                              lua/ge/extensions/gt3CrewChief.lua
                                                              Engine.Audio.intercomPlayPacenote
                                                              (AudioChannelIntercom = the radio)
```

## Why the audio is played by Lua, not by the app

BeamNG's CEF layer has **no audio output**. Nothing under the game's own `ui/`
tree uses `AudioContext` or `new Audio()`; BeamNG plays every UI sound from Lua
with `Engine.Audio.playOnce('AudioGui', ...)`. A WebAudio player inside an app
therefore schedules, decodes, reports `ctx.state = 'running'` and is completely
inaudible — which is exactly the failure this app shipped with.

The rally co-driver solves the same problem and is the reference
implementation (`lua/ge/extensions/gameplay/rally/audioManager.lua`): it hands a
file to the intercom channel.

```lua
local channelId = Engine.Audio.intercomPlayPacenote({ filename = path })
Engine.Audio.intercomStopPacenote(channelId)
```

That is the supported way to play an arbitrary voice clip in game, and it is
routed through `AudioChannelIntercom`, i.e. the car radio, so it is mixed and
ducked as a radio should be.

The split of responsibility is deliberate:

| Layer | Owns |
| --- | --- |
| UI (`app.js`) | *what* to say: conditions, priority (0..100), driving mode (`auto`/`driver`/`broadcast`), cooldowns, exact wording (clip ids) |
| Lua (`gt3CrewChief.lua`) | *how* it is said: clip normalization (exact numbers), priority-descending queue, high-G gating (4 slots, 2.5s expiry), preemption, safe ducking, channel cleanup |

`Player` (WebAudio) is still in the file and is used by the browser harness,
where there is no `bngApi`. In game `createPlayer()` returns `IntercomPlayer`,
so the same director drives either path.

## Scope: this is not the IMSA/WEC script

The series is **single class, 3 laps, no pit stops, no penalties, no safety
car**, and the mission preheats tyres to operating temperature at launch. The
call set is cut accordingly:

| Implemented | Deliberately absent |
| --- | --- |
| green flag, chequered flag | FCY / VSC / Code 60 / safety car / wave-by |
| lap count, final lap | pit entry, box box, driver change, fuel-to-the-end |
| position change, gap ahead | track limits, black-and-white, drive-through, meatball |
| fastest lap | multi-class / prototype traffic calls |
| TC / ABS / map confirmations | "watch cold tyres" (the tyres are preheated) |
| water temp, fuel low, damage | strategy (no pit window exists yet) |
| same-class defending, slipstream | |
| blue flag (being lapped) | |

`phrase.tyresTemp` says "Tyres at temperature." rather than warning about cold
tyres: `script.lua` calls `luukstyrethermalsandwear.preheatTyres('soaked')` at
launch, so a cold-tyre warning would contradict the car.

## Files

| Path | Role |
| --- | --- |
| `ui/modules/apps/GT3CrewChief/app.js` | context builder, call table, director, `IntercomPlayer` + dev WebAudio `Player`, Angular directive |
| `ui/modules/apps/GT3CrewChief/app.html` | app shell + hidden diagnostics panel (`position:fixed`, escapes the 1×1 app box) |
| `ui/modules/apps/GT3CrewChief/app.json` | app registration (1×1 px, audio only) |
| `lua/ge/extensions/gt3CrewChief.lua` | **engine-side playback**: clip resolution, queue, spacing, `intercomPlayPacenote` |
| `ui/modules/apps/GT3CrewChief/audio/<pack>/lines.json` | source text, one line per clip id |
| `ui/modules/apps/GT3CrewChief/audio/<pack>/*.wav` | rendered clips (PCM16 mono 22.05 kHz) |
| `ui/modules/apps/GT3CrewChief/audio/<pack>/manifest.json` | clip id → file + duration |
| `ui/modules/apps/GT3CrewChief/audio/<pack>/voicepack.js` | base64-bundled clips for the offline browser harness |
| `tools/build_crewchief_voicepack.ps1` | SAPI render + trim/normalise + manifest + voicepack.js |
| `tools/test_gt3_crewchief.js` | director/phrasebook tests + asset audit |
| `tools/test_gt3_crewchief_intercom.js` | JS side of the engine-intercom contract |
| `tools/check_lua_syntax.js` | heuristic block/bracket check for Lua (no Lua toolchain here) |
| `docs/mockups/apps_harness/crewchief.html` | browser harness, including an in-game command-path test |
| `settings/ui_apps/layouts/mission/aiRace*.uilayout.json` | registers the app |
| `vehicles/scintilla/input_actions_gt3.json` | crew chief keybinds (mute / radio test / panel / status) |

## Call table

Priority classes: **safety 100 > reliability 80 > telemetry 70 > strategy 60 > pace 50 > battle 40 > traffic 30**.
Flags outrank coaching: `start.green` sits at 90 and `finish.chequered` at 95.

Exposed priority bands (`extensions.gt3CrewChief.PRIORITY`):
| Name | Value | Used by |
| --- | --- | --- |
| `traffic` | 30 | gap behind, defending, slipstream |
| `battle` | 40 | clean air, battle trend |
| `pace` | 50 | position, lap count, lap time, fastest lap, sector delta |
| `strategy` | 60 | fuel low, fuel to end, fuel margin |
| `telemetry` | 70 | tyre/brake temperature, aero damage |
| `reliability` | 80 | water temp / engine |
| `start` | 90 | green flag |
| `finish` | 95 | chequered flag |
| `safety` | 100 | blue flag, puncture / major damage, spotter, hazard |

## Driving modes (`AUTO / DRIVER / PACE`)

The HUD and Lua radio support three driving modes:
- `auto` (default): inspects race payload (`session.aiMode`, `player.aiControlled`, `standings[].aiControlled`, `vehicles[].aiControlled`). When the player car is driven by AI (e.g. pace testing), it automatically resolves to `broadcast`.
- `driver`: forces full driver coaching regardless of whether AI is driving.
- `broadcast`: radio functions strictly as a race-control and broadcast feed. Suppresses autonomous driver coaching (`updateSpotter`, hazard/landmark radar, ghost delta coaching, setup acknowledgements, spin/recovery chatter, fuel/telemetry/aids coaching). UI race control calls, query radio (`queryRadio`), and manual tests still play.

The HUD provides a clickable `MODE` button cycling `AUTO -> DRIVER -> PACE`. The choice is persisted in `localStorage['gt3.crewchief.mode']` and pushed to Lua via `extensions.gt3CrewChief.setDrivingMode('driver'|'broadcast')`.

## Director rules

- **Preemption & Queue**: Lua maintains a priority-descending queue (max 24 items). A new transmission preempts playback if `priority >= 100` (safety) or `priority >= playing.priority + 15`. Preemption stops the current clip and drops queued calls below the new priority.
- **High-G Gating**: Raised thresholds (`gLat > 1.45` or `gLong < -1.15`) prevent talking during heavy braking or apex loading on the Nordschleife; gate releases below 0.95 / -0.45 for 300 ms. Only calls with `priority < 80` are gated. Up to 4 deferred calls are preserved and release when the gate opens or after a 2.5 s timeout.
- **Safe Ducking**: Only ducks channels whose original volume can be read, and restores only those read volumes.
- **Exact Numbers**: `normalizeClips` preserves exact decimal and count atoms (`word.gap word.ahead num.1 num.point num.2`), never replacing them with canned phrases.
- **Minimum spacing**: 900 ms between transmissions, max 8 calls / 10 s for calls below reliability. Safety and reliability bypass the rate limit.
- **Queue TTL**: 4 s; a queued call older than that is dropped.
- **Re-validation**: calls with `hold` are re-tested against the *current* context before speaking.
- **Mute**: UI button mutes coaching for 60 s; keybind mutes for 20 s. Safety and reliability still speak.

## Text and clips

Calls never contain recorded sentences with numbers. They emit clip-id arrays:

```js
['word.gap', 'word.ahead', 'num.4', 'num.point', 'num.7']   // "gap ahead four point seven"
['word.lap', 'num.2', 'word.of', 'num.3']                    // "lap two of three"
```

`Phrasebook.num()` composes 0–999 from atoms; `Phrasebook.digits()` speaks a
decimal digit by digit. Fixed lines such as `phrase.green` stay whole so they
sound natural.

### Rebuilding the pack

```powershell
# Neural TTS render (recommended: Microsoft Edge neural voices)
python tools/build_neural_crewchief.py --force

# Re-render only specific clip ids
python tools/build_neural_crewchief.py --force --only phrase.green,num.1

# CrewChiefV4 authentic voice bridge (spotter, lap quality, damage, wisdom)
python tools/build_crewchief_cc4_bridge.py

# Fallback SAPI 5 render
powershell -ExecutionPolicy Bypass -File tools/build_crewchief_voicepack.ps1 `
  -Pack crewchief_en -Voice "Microsoft Hazel Desktop" -Rate 2
```

The neural builder synthesises a cast of 3 distinct motorsport radio personas at 44.1 kHz:
- **Race Engineer (`en-GB-RyanNeural`)**: calm, analytical British engineer for strategy, telemetry, and pace.
- **Spotter (`en-US-ChristopherNeural`)**: punchy, urgent American spotter for door-to-door combat and predictive divebomb warnings.
- **Race Control (`en-GB-SoniaNeural`)**: formal track marshal for flags, sector yellows, and track clear calls.

All 249 clips are processed through a broadcast motorsport radio chain:
- **Bandpass (260 Hz to 3600 Hz)**: 4-pole Butterworth filter cutting sub-bass rumble and transceiver carrier ceiling.
- **Helmet Microphone Proximity (+2.5 dB @ 750 Hz, Q=1.4)**: simulates electret boom mic nasal acoustic resonance inside a racing helmet.
- **Intercom Presence (+4.0 dB @ 2.8 kHz, Q=1.2)**: crisp vocal bite that slices through twin-turbo GT3 engine roar.
- **Analog Radio Saturation**: soft-knee `tanh` harmonic overdrive with second harmonic warmth.
- **Punchy Dynamics**: 2.8:1 compression with -15.0 dBFS target speech RMS and -1.0 dBFS peak limiting.
- **Spatial Spotter**: stereo directional panning (left/right audio channels) for spotter proximity calls.
- **Full-Sentence Combos**: 28 pre-rendered natural gap combinations (0.2s to 5.0s) eliminating robotic number stitching.
- **Multi-Variant Deliveries**: randomized variations for green flag, chequered flag, fastest lap, personal bests, and race lead.

### Keybinds & Interactive 2-Way Push-To-Talk (PTT)

| Action | Title | What it does |
| --- | --- | --- |
| `gt3_crewchief_talk` | Crew Chief: Talk to Engineer (PTT) | Multi-tap radio button: tap for race situation, double-tap for car health/temps, triple-tap for pace delta, hold for radio check |
| `gt3_crewchief_query_gap` | Crew Chief: Query Gap Ahead / Behind | Direct button: spoken gap update to leader, car ahead, or car behind |
| `gt3_crewchief_query_health` | Crew Chief: Query Vehicle Health & Temps | Direct button: engine water temp, tyre temperatures, and damage report |
| `gt3_crewchief_query_pace` | Crew Chief: Query Pace & Delta | Direct button: live pace comparison against leader and personal best |
| `gt3_crewchief_query_fuel` | Crew Chief: Query Fuel Status | Direct button: remaining fuel margin and lift-and-coast strategy |
| `gt3_crewchief_mute` | Crew Chief: Clear, no coaching | Mutes coaching (pace/traffic/aids) for 20 s; safety and reliability still speak |
| `gt3_crewchief_test` | Crew Chief: Test radio | Plays radio lines and runs pack self-test |
| `gt3_crewchief_panel` | Crew Chief: Diagnostics panel | Shows or hides the on-screen diagnostics HUD |
| `gt3_crewchief_status` | Crew Chief: Report status | Writes radio telemetry and state to log |

All four broadcast `guihooks.trigger('GT3CrewChief', {cmd=...})`, received as
`scope.$on('GT3CrewChief')`. Other commands: `{cmd='unmute'}`, `{cmd='reset'}`,
`{cmd='say', id='phrase.green'}`.

## Audio path

In game:

```text
Director -> IntercomPlayer -> bngApi.engineLua(
    extensions.gt3CrewChief.play('phrase.green,num.1', 70))
  -> gt3CrewChief.lua queue
  -> Engine.Audio.intercomPlayPacenote({ filename = '/ui/.../phrase.green.wav' })
  -> AudioChannelIntercom (the radio bus, 0.8 in settings.json)
```

One clip plays at a time and the queue advances from the manifest durations, so
a phrase never overlaps itself. Identical sequences closer than 350 ms are
dropped (the layout is re-applied during mission load and used to fire every
call twice). `stop` and `mute` call `intercomStopPacenote`, so a preempted call
really does go quiet instead of finishing over the top of the replacement.

In the browser harness (no `bngApi`), the original WebAudio path is used:
`highpass 320 Hz → lowpass 3.4 kHz → tanh waveshaper → compressor → gain`, with
35 ms squelch bursts. That chain is **not** in the in-game path — the intercom
bus provides the radio character and the clips are already band-limited by the
SAPI render and the radio treatment baked into the pack.

## Tuning

`app.js` → `Director.cfg`: `minSpacingMs`, `interruptMargin`, `maxPer10s`,
`queueTtlMs`, `queueMax`, `mutePriority`. Every call owns its `cooldownMs`.
Per-call `text` is the debug label; set `window.GT3CrewChief.verbose = true` to
stream decisions to the UI console (`queue` / `play` / `stale` / `cooldown` /
`mute`).

## Verification

```bash
node tools/test_gt3_crewchief.js             # 48 tests: director, exact wording, broadcast, CC4 integration, assets
node tools/test_gt3_crewchief_intercom.js    # 11 tests: engine-intercom contract, priority, bypassGate
node tools/test_gt3_crewchief_directive.js   # 10 tests: ownership + diagnostics panel
node tools/test_gt3_crewchief_lua.js         # 12 tests: Lua engine priority queue, gating, safe ducking
node tools/check_lua_syntax.js lua/ge/extensions/gt3CrewChief.lua
```

Then, in the browser harness (no game needed):

```bash
py -m http.server 8099 --bind 127.0.0.1
# open http://127.0.0.1:8099/docs/mockups/apps_harness/crewchief.html
```

Click **Test in-game intercom path** — it prints the exact Lua commands the app
will send. A healthy result is three lines:

```text
if not extensions.gt3CrewChief then extensions.load('gt3CrewChief') end
if extensions.gt3CrewChief then extensions.gt3CrewChief.play('phrase.green,phrase.tyresTemp', 70) end
if extensions.gt3CrewChief then extensions.gt3CrewChief.stop() end
```

In game, bind **Crew Chief: Test radio** and press it. The log should show:

```text
[GT3-CrewChief] radio ready: 58 clips via /ui/modules/apps/GT3CrewChief/audio/
[GT3-CrewChief] selftest: 58 clips resolve, 0 missing
[GT3-CrewChief] playing /ui/modules/apps/GT3CrewChief/audio/phrase.green.wav (1385 ms, channel 3)
```

If you see `radio ready` but no `playing`, the file reached the extension but
FMOD rejected it. If you see `playing` and hear nothing, the problem is the
`AudioChannelIntercom` bus or the output device, not the mod.

Other checks:

1. Green flag plays once, followed by the tyre-temperature line — not cold-tyre
   advice.
2. Changing TC/ABS/map on the wheel speaks the new level once, not repeatedly.
3. A position change mid-lap speaks the new position; rapid changes do not
   stack up.
4. Trigger "Clear, no coaching": pace/traffic stop, a blue flag still plays.

## Risks / unverified in-game

| Risk | Why it matters | Mitigation |
| --- | --- | --- |
| ~~CEF may refuse to fetch `/ui/...` binaries~~ | resolved: CEF has no audio output at all | playback moved to `Engine.Audio.intercomPlayPacenote`; the manifest is only used for durations and a failed fetch no longer gates calls |
| WAV support in the intercom decoder | no sound, `intercomPlayPacenote` returns no channel | the resolver also accepts `.ogg`, `.flac` and `.mp3`; a nil channel is logged as an error and surfaced as a GUI message |
| Intercom bus volume | quiet or silent radio while vehicle SFX is fine | uses `AudioChannelIntercom` (0.8 in `settings.json`); confirm in Audio options |
| `streams.damage` shape is not defined in this repo | `safety.damage` may never fire | `worstDamage()` scans defensively up to depth 2 and only reads 0..1 values |
| Water-temp key | would silence the engine call | reads `electrics.watertemp`, with `waterTemperature` as a fallback |
| Layout re-apply during mission load | duplicate instances played every call twice | `root.GT3CrewChiefOwner` token; only the newest directive ticks, speaks, or releases shared state |

## Not implemented (on purpose)

Pit strategy, penalties, safety-car procedures, multi-class traffic and tyre
degradation calls. The director and manifest are ready for them, but adding the
vocabulary before the systems exist would put lines in the driver's ear for
events the race cannot produce.
