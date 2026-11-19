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
| UI (`app.js`) | *what* to say: conditions, priority, cooldowns, wording (clip ids) |
| Lua (`gt3CrewChief.lua`) | *how* it is said: clip resolution, queue, spacing, interruption, channel cleanup |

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

Priority classes: **safety 100 > reliability 80 > strategy 60 > pace 50 >
traffic 30**. `start.green` sits at 90 and `finish.chequered` at 95 so a flag
outranks coaching.

| Id | Pri | Cooldown | Fires when |
| --- | --- | --- | --- |
| `safety.blueFlag` | 100 | 15 s | player row `blueFlag` rises |
| `safety.damage` | 100 | 30 s | worst damaged part > 0.65 (tyres → "puncture") |
| `finish.chequered` | 95 | 6 s | `session.state` becomes `finished` |
| `start.green` | 90 | 4 s | `session.state` becomes `racing` |
| `start.tyres` | 85 | 4 s | within 4 s of the green |
| `reliability.engine` | 80 | 45 s | `electrics.watertemp` ≥ 105 °C for 3 s |
| `pace.finalLap` | 70 | 12 s | leader lap reaches `laps` |
| `strategy.fuelLow` | 60 | 60 s | fuel < 15 % (re-arms above 25 %) |
| `pace.position` | 50 | 2.5 s | player position changes |
| `pace.fastest` | 50 | 12 s | player takes the session fastest lap |
| `pace.lap` | 45 | 1.5 s | leader lap changes, 2 ≤ lap < total |
| `traffic.defending` | 30 | 12 s | car ahead `DEFENDING` and < 1.5 s |
| `traffic.slipstream` | 30 | 15 s | draft state `slipstream` for 1.5 s |
| `pace.gapAhead` | 30 | 20 s | gap changes ≥ 0.5 s or 2 laps elapsed, ≤ 10 s |
| `aids.tc` / `aids.abs` / `aids.map` | 30 | 1.5 s | level changes |

## Director rules

- **Safety always cuts in.** Any call at safety priority interrupts a lower
  class. Equal priority never interrupts, so two safety calls cannot fight.
- **Everything else needs a class jump** of at least `interruptMargin` (20) to
  preempt. Pace cannot trample traffic for the same reason.
- **Minimum spacing** 900 ms between transmissions, **5 calls / 10 s** for
  calls below reliability. Safety and reliability bypass the rate limit.
- **Queue TTL 4 s**; a queued call older than that is dropped.
- **Re-validation**: calls with `hold` are re-tested against the *current*
  context before speaking. A queued "gap ahead 1.2" is discarded if the gap
  opened while it waited. This is what prevents stale radio.
- **Coalescing**: a new trigger for a queued id replaces the queued one.
- **"Clear, no coaching"** (`director.mute(20)`) drops and suppresses everything
  below reliability for 20 s. Safety and reliability still speak.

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
# full render with a British SAPI voice
powershell -ExecutionPolicy Bypass -File tools/build_crewchief_voicepack.ps1 `
  -Pack crewchief_en -Voice "Microsoft Hazel Desktop" -Rate 2

# re-render only some lines
... -Only "phrase.finalLap,phrase.green"

# after replacing wavs by hand or with recorded audio, rebuild the manifest
... -ManifestOnly
```

The script renders to PCM16 mono 22.05 kHz, trims leading/trailing silence,
peak-normalises to −3 dBFS and applies a 5 ms fade so clips do not click. It
writes the manifest without a BOM (a BOM breaks `JSON.parse` in CEF).

Available voices on this machine: `Microsoft Hazel Desktop` (en-GB),
`Microsoft David Desktop`, `Microsoft Zira Desktop` (en-US).

### Swapping in a recorded voice pack

1. Copy `audio/crewchief_en` to `audio/<your_pack>`.
2. Replace or re-record the `.wav` files with the same ids (`.ogg` works too —
   update the manifest `file` fields).
3. Run the builder with `-ManifestOnly` to regenerate durations.
4. Set `localStorage['gt3.crewchief.pack'] = '<your_pack>'` in the UI console,
   or change the fallback in `app.js`.

No code change is required: the director only emits ids.

## Keybinds

| Action | Title | What it does |
| --- | --- | --- |
| `gt3_crewchief_mute` | Crew Chief: Clear, no coaching | mutes coaching (pace/traffic/aids) for 20 s; safety and reliability still speak |
| `gt3_crewchief_test` | Crew Chief: Test radio | plays two lines and runs the pack self-test — use this to confirm audibility after any change |
| `gt3_crewchief_panel` | Crew Chief: Diagnostics panel | shows the on-screen panel: mode, clip count, queue depth, plays, drops, errors |
| `gt3_crewchief_status` | Crew Chief: Report status | writes the same summary to `beamng.log` |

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
node tools/test_gt3_crewchief.js             # 30 tests: director, wording, assets
node tools/test_gt3_crewchief_intercom.js    #  8 tests: engine-intercom contract
node tools/test_gt3_crewchief_directive.js   #  7 tests: ownership + diagnostics panel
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
