# GT3 Crew Chief

The Race Control broadcast and vehicle streams feed the JS director in
`GT3CrewChief/app.js`. The director chooses a clip sequence, priority, cooldown,
and condition for each transmission. Lua plays through BeamNG's engine
intercom, using the same audio bus as the rally co-driver.

## Calls

| Priority | Category | Behavior |
| --- | --- | --- |
| 100 | Key moments | Green, chequered, a personal race-fastest lap, and a purple sector bypass cooldown and high-G gating. |
| 100 | Safety | Blue flag, caution, puncture, and severe damage use the current flag or damage reading. |
| 80 | Reliability | Engine overheating and measured brake fade use a 45 s category cooldown. |
| 70 | Racecraft | Road-relative nearby traffic supplies left, right, clear, hold your line, still there, commitment, and backing-out cues. The minimum interval is 1.5 s. |
| 50 | Sector delta | A recorded S1, S2, or S3 crossing speaks the measured difference from the previous personal best and the leader when each reference is available. |
| 40 | Lap quality | One comparison with the personal best per completed lap. |
| 30 | Traffic | Position and gap updates validate against the current order and gap. |

A sector crossing is published with its lap, sector number, elapsed time,
previous personal best, and race clock. S3 is recorded at the finish line
before timing advances to the next lap. Late packets and repeated frames
cannot manufacture new sectors.
An unmuted driver hears the available comparisons in the same transmission
as the purple-sector announcement. Muted and broadcast modes retain the
short purple announcement.

AUTO keeps the driver's mode selection in local storage and resolves the
radio to PACE when AI is driving the player. DRIVER enables full coaching.
PACE keeps race-control and immediate race moments. Manual radio queries
remain available in either mode.

## Vehicle health

The intercom samples the current player vehicle every 400 ms. Wheel breakage
and tyre deflation are separate observations for each corner. Engine breakage,
brake surface temperature and coolant temperature are separate observations.
The UI expires the snapshot after 1.2 seconds and discards old vehicle and
reset generations. The manual health query reports current faults and heat or
states the limits of the current reading. Suspension and body damage coverage
requires validated vehicle signals.

Automatic damage calls track each fault independently of flag calls and
revalidate it when the intercom is ready to start. An unplayed fault can retry
after the queue expires. A confirmed repair or new vehicle generation clears
the old incident.

## Playback

Lua accepts up to 16 priority-ordered transmissions. A three-second TTL
limits how long they can wait. Just before the first clip, Lua emits
`GT3RadioValidate` with the transmission token. Only the current directive owner
can confirm it against fresh timing and traffic data. A rejected or expired
token disappears quietly.
The first clip's playback event acknowledges the transmission after the engine
opens its audio channel. A directional clear call depends on the last side
actually spoken. A rejected or failed side call leaves that memory alone.
Driver changes and session resets discard old acknowledgments.

New side or three-wide warnings bypass the previous side's cooldown. Routine
position and gap updates stay quiet while a car is alongside. The driver gets
a measured fuel percentage at the first lap crossing at or beyond halfway,
when it precedes the final lap. The final-lap call follows the driver's own
lap count.

Priority 100 and a priority increase of at least 15 can interrupt a
transmission while it plays or between its clips. The engine puts 65 ms
between words and digits, 160 ms from a phrase into a readout, 320 ms
before another phrase, and 450 ms between separate transmissions.
Below priority 70, braking below
−1.1 G or lateral load above 1.4 G defers up to four transmissions for at most
two seconds. Clips resolve through the pack manifest.

The actual intercom playback event reveals the HUD. Eight silent seconds
collapse it to zero height and opacity over 300 ms. Radio check, mute, and push-to-talk remain available through the vehicle inputs.
The mode selector stays on the mini-HUD.

## Voice pack and checks

The English pack uses CC4 recordings and dedicated speech WAVs. Calls
such as track hazards, setup acknowledgments, and timing readouts use
their own WAVs. The two partial or unavailable health replies use speech
rendered locally with Windows. The game and offline harness use the same
manifest. After changing the manifest or WAVs, run
`node tools/build_voicepack_js.js` to rebuild the offline pack.

```powershell
node tools/test_gt3_crewchief.js
node tools/test_gt3_crewchief_intercom.js
node tools/test_gt3_crewchief_directive.js
node tools/test_gt3_crewchief_lua.js
node tools/check_lua_syntax.js lua/ge/extensions/gt3CrewChief.lua
```

The rebuilt test script exercises 71 JS and LuaJIT cases. Legacy browser
harness and manual compatibility entry points remain alongside the managed
game route. For visual testing, open the full HUD harness with `?radio=1` to
trigger an on-screen left call and observe its timeout.

Live BeamNG playback confirmed the commit, car-left and clear-left
sequence during the pass in run 20261122T001727Z_7462844. In run
20261122T002502Z_7917876, the intercom read all three leader deltas
after the watched car crossed each timing line. S1 was 2.5 s slower,
S2 was 0.5 s slower after rounding the recorded 0.45 s, and S3 was
0.3 s faster. The purple S3 clip played ahead of the numerical comparison.
In the later Hedwigshöhe trial 20261122T225739Z_4684563, the intercom
played one leader comparison at each first-lap crossing, including the
combined purple transmissions at S2 and S3.
The same trial reached a second-lap personal-best comparison. A brake
temperature call interrupted it. Live coaching now requires measured
brake fade for that reliability warning, and the test suite covers timing
through a temperature spike.
