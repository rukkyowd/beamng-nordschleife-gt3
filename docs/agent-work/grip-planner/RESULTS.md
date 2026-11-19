# Grip planner implementation and validation

Implemented directly without delegation. Previous nativeAi.lua is in baseline/.

## Changes

Mission GT3 speed planning now uses a grip-derived budget with 5% reserve above the previous aggression-limited budget, bounded to at most 10% additional acceleration demand for initial validation. It never exceeds the AI grip estimate. Aggression still affects other native driving behavior; this is not a fully calibrated tire or aero model. Load-dependent native grip is retained; no invented aerodynamic coefficient is introduced.

The main planner vertical-curvature calculation now distinguishes compression from crest by the signed change of grade. Compression no longer generates a crest/unloading ceiling. This does not remove lateral or suspension constraints, nor establish that every compression is safe flat out.

Native route horizon can extend up to550m using braking distance plus reaction margin, never shortening the original horizon. Native backward speed integration is retained; no pedal smoothing is added that could delay required braking. The previous checkpoint envelope remains shadow-only.

Telemetry exposes plannerGripBudget/nativeGripBudget, speed-profile mode, native horizon length/count, local horizontal and crest ceilings, future path indices, and constraint reason propagated through the backward solver. Future path indices are native route indices, not mission checkpoint IDs. Endpoint and traffic constraints remain labelled. Up to64 planned points are recorded, with a truncation flag. The interpolated/smoothed target can differ from a single node ceiling; provenance is the backward node chain, not a proof of physical necessity. Forward+backward and legacy profile branches need additional provenance review if used outside mission Back mode.

## Offline comparison

Reusable tools/compare_gt3_pace_nodes.py matched337 nodes across the agreed set-speed reference and recent normal/mixed runs. Excluded samples within3s of >10deg slip, line offset >.75m and wheel loads <200N. reports/grip_planner/matched_nodes.json holds medians, sample counts and braking times. These are investigation candidates, not automatic safe speed limits; damage, entry speed and environmental differences remain uncontrolled.

## Checks and live result

Seven checks passed: grip/grade/horizon policy, real native source LuaJIT and speed solver, actual25Hz telemetry sampler, native governor, shadow preview, obstacle awareness, restored acceleration taper.

Existing live race was observed to end before restarting. Started mission with existing user settings through MCP. Validation run20261108T224235Z_1941264, AI58536, successfully loaded new source: at sim21s budget1.408 vs native1.28, horizontal-curvature limiting path index15, preview shadow-only. Stopped at about35.56s after damageSum54932796 was reported following an unsettled low-speed launch. No pre-launch damage baseline was measured, so time/cause of damage is not established. Physics is paused and telemetry closed with validation_damage_detected. Monitor outcome capture_ended. This is not a valid clean-car pace test. No lap-time or stability improvement is claimed.

Remaining work: resolve clean grid/start behavior, repeat normal-planning validation with damage baseline/deltas, inspect active constraints at Kottenborn/Fuchsroehre/Kesselchen, and calibrate budget from sustained clean dynamics. Full-lap corner-capacity/aero calibration and proven curb/barrier clearance remain uncompleted. Do not increase budget again based solely on this aborted test.
