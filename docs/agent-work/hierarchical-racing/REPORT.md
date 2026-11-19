# Custom racing controller — October 8, 2026

Implemented directly by Astra after the user prohibited Flash. No further agent was used. This is a deterministic, uncalibrated controller, not a trained policy or a demonstrated race-performance result.

The active pilot now owns steering and pedals. `raceTrajectory.lua` creates a smooth offset trajectory, computes its curvature, plans a backward braking envelope and tracks that same trajectory. `gt3RacePilot.lua` reads vehicle observations and applies controls. The GE director supplies traffic and authoritative current-lap counters. Mission registration, human exclusion, spectating, countdown/green and finish/reset remain in place.

## Runtime and authority

The supported `input.setAllowedInputSource` API permits only `gt3RacePilot` for steering, throttle, brake and parking brake while active. Native AI stays enabled for mission route/lifecycle and the explicit disable-AI takeover signal, but its control events are rejected. Its planning still consumes CPU. No AI function/upvalue, installed game file or vehicle physics is patched.

Pedal overrides are written by the order-450 controller before the order-500 main controller consumes them. Steering uses `input.event` and the supported `FILTER_AI` path; it is consumed next graphics update with native AI steering rate smoothing. This bypasses user gamepad/wheel steering assists. There is no invented `steeringOverride`, physics-rate steering guarantee or instantaneous actuator response. Current steering lock/wheelbase defaults (0.488 rad / 2.7 m) need calibration for the fitted GT3 steering geometry.

Grid hold uses service and parking brakes, not global vehicle freeze. The supported `setGearboxMode` API switches to realistic pedal semantics during grid/low-speed brake and spin/rejoin holds, preventing arcade brake-to-reverse behavior; normal racing and an active rejoin return to native automatic arcade shifting. Owned gearbox behavior is restored on release. This was checked against the installed GT3 sequential gearbox and native shift logic. Release clears only owned overrides and owned event latches and restores captured source policies. Changed external ownership is preserved. Human control is protected; disabling native AI while racing releases the custom pilot. Selecting a registered opponent to spectate does not itself disable it. Disable the pilot or native AI before manually driving an opponent.

## Behavior coverage and limits

| Requested behavior | Active implementation and practical limits |
|---|---|
| 1. Grip/slip awareness | Friction-circle pressure budget; body slip and observed wheel rotational/side slip reduce drive demand. The slip-angle threshold is calibrated, not a universal measured tire peak. |
| 2. Trail braking | Brake pressure falls with measured lateral load and brake release is rate limited. Native ABS remains active. |
| 3. Dynamic braking | Actual trajectory, grade/bank/crest, observed brake thermal efficiency, available fuel mass and damage reserves constrain speed/deceleration. Tire temperature and tire wear are unavailable; they are explicitly false in capability telemetry. |
| 4. Slide catch | Path-yaw error adds counter-steer; body/tire slip feathers throttle. Steering and pedal slew limits apply. |
| 5. Curb/elevation response | Vertical curvature affects normal-load capacity; low observed wheel contact reduces throttle and steering rate. Contact loss is a proxy, not a curb/sausage-height detector. |
| 6. 360 proximity | Four-second swept longitudinal/lateral intervals with TTC and vertical filtering. Stale snapshots cannot authorize new maneuvers; stale traffic caps speed at 12 m/s. |
| 7. Overlap lane hold | Vehicle dimensions plus cushion constrain the permitted lane; no feasible corridor produces a brake hold. The target stays on its assigned side while overlap persists. |
| 8. Parallel cushion | Configurable 0.5–1 m buffer, default 0.7 m, beyond combined vehicle widths. |
| 9. Accordion anticipation | All forward cars in the snapshot constrain a stopping envelope, including vehicles beyond the nearest leader. |
| 10. Drafting | Aligns in the lead car's wake on straights and prepares a pass when feasible; wake reduces aero-grip reserve. Does not add artificial propulsion or promise a draft speed gain. |
| 11. Passing/cutback | Feasible inside preparation, inside-overlap state and late inside target against a wide opponent. Lane transitions are collision checked and speed limited by their curvature. No physically unsupported extra braking allowance. |
| 12. Defense | A committed inside move before braking; retains its target under braking and yields to overlap constraints. |
| 13. Blue flags | Requires authoritative `race.states[id].currentLap`; a faster car alone cannot trigger it. Holds its current line and slows modestly on straights. Missing lap data disables this tactic. |
| 14. Hazards | Stops or selects a clear lateral corridor around stationary/spinning traffic. Sideways dimensions and spinning envelopes are expanded. Unregistered loose debris is not a sensed vehicle. |
| 15. Spin hold | Body slip over 90 degrees triggers full service brake, zero throttle and centered steering until nearly stopped. ABS remains enabled, so this does not guarantee literally locked wheels. |
| 16. Safe rejoin | Stops off track and requires fresh traffic, a one-second clear-gap observation, no predicted vehicle in the merge region, alignment within 15 degrees and a shallow target path. Rejoin speed is capped at 6 m/s. Badly aligned, upside-down or distant cars hold for a reset; no reverse/three-point recovery is implemented. |
| 17. Damage adaptation | Broken/deflated wheels, brake-efficiency loss and deformation reduce speed/grip/braking/aero reserves. Deformation is a conservative damage proxy, not measured missing-wing downforce or suspension calibration. There is no pit-lane geometry, so autonomous pitting is unavailable and stated in telemetry/HUD. |

The attached outside-line problem is addressed through actual offset-path curvature, bounded exit width, a configurable off-line grip model and concession when an overlapping inside car is ahead and the outside speed is infeasible. The controller slows while keeping its side; it does not cross an occupied lane to tuck in. An outside path is not assumed to have a smaller radius: mirrored-circle tests verify radius comes from geometry.

The grip penalty uses distance from the ribbon centre as a clean-line proxy. Track widths/edges are the existing ribbon estimates; no claim of surveyed barrier clearance is made. Traffic prediction is constant velocity between 10 Hz snapshots, expires after 0.5 seconds, and considers at most 64 cars. A 450 m lookahead cannot cover arbitrary starting speeds. These are material boundaries for live validation.

## Verification

Passed using the installed Python 3.13 + Lupa LuaJIT 2.1 and Node:

- `tools/test_gt3_trajectory.py`: real production planner/controller math; mirrored curvature/steering, lane-transition curvature, off-line grip, future hairpin, traffic queue, overlap/squeeze/TTC, draft/pass/cutback/defense, hazards, blue flags, concession, spin, fresh-gap rejoin, damage/fuel budget and closed-loop bicycle tracking.
- `tools/test_gt3_racing.py`: existing geometry regression plus real pilot/director execution with engine-boundary doubles; stage/green, protected human, spectating, explicit manual takeover, source arbitration, external ownership preservation, actual observation adapters, invalid data, lifecycle, syntax, encoding and JSON.
- `tools/test_gt3_mission.py`: actual mission constructor, discovery naming, graph endpoints and spawned-ID lifecycle.
- `tools/wire_gt3_racing.py`: legacy scenario stage/green/finish wiring.
- `node tools/test_gt3_hud.js`: HUD selection, labels, attachment and stale telemetry.

Real 1,732-station ribbon benchmark with five nearby opponents sampled 217 locations at 45 m/s, approximately 0.4–0.57 ms per car/tick in these offline runs. This excludes BeamNG physics, GE collection, native planning and rendering; it is not an in-game FPS claim. The bicycle test runs 20 seconds in each direction and checks bounded controls and ribbon containment; it does not model tires, suspension, input smoothing or collisions.

Both bridges reported disconnected; `simulator_connect(launch=false)` failed with `BNGDisconnectedError`. No live reload, launch, full lap, corner-speed, multi-car pass, recovery or HUD-render acceptance is claimed.

## Required in-game acceptance

1. Reload game Lua and restart **Scintilla GT3 Nurburgring Nordschleife Race** from the mission menu. An existing graph/controller in memory does not update from file edits. Add/open GT3 Race Control.
2. Confirm opponents hold during countdown, release on green, show `custom_trajectory`, and receive fresh traffic. Check the original human car remains manual. Tab to watch an opponent; disable native AI to verify manual takeover and cleared controls.
3. Start with a single opponent and conservative speed calibration. Verify steering direction/lock and wheelbase before raising pace. Record commanded versus measured pedals/steering, speed ceiling, slip and actual track clearance.
4. Validate a full lap, including crests and braking transitions. Then test two-wide sweepers, a three-car braking queue, a stopped/sideways obstruction, outside concession, and spin/off-track rejoin with approaching traffic.
5. Verify finish/reset/disable cleanup. Tire-temperature/wear tuning and autonomous pit return require additional real telemetry/geometry; do not treat their capability flags as implemented features.

Exact originals and hashes: `docs/agent-work/hierarchical-racing/baseline.zip` and `baseline.json`. Current patch inventory and diff are in the same folder. No commit, push, game installation edit or deployment occurred.

---

# Historical implementation notes (superseded by the section above)

