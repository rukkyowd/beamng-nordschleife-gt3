# Physical map, feasible line and calibrated speed envelope

User goal remains the full pipeline and verified use for GT3 AI pace. Work is single-agent under the user's no-worker instruction.

## Contract

- Use the loaded November 5 Nordschleife map collision geometry, not assumed navigation decal limits.
- Extract material boundaries, road normals/bank, elevation, curb transitions and live barrier clearances with source hashes.
- Build a closed, continuous line inside the physical corridor, accounting for the measured vehicle dimensions and swept footprint.
- Compute curvature at consistent distances and check steering continuity. Do not restore the failed incremental nativeLinePlanner optimizer.
- Use earlier mixed set-speed and controlled runs as achieved performance evidence, separating car dynamics from geometry. Fit load-vs-speed with gravity/road curvature accounted for.
- Generate acceleration/coast/brake envelopes from that line and calibrated physical inputs. Do not label entire sectors flat out by name or turn every sample into a speed floor.
- Integrate with mission-owned native AI, expose model provenance and limiting reasons in telemetry, verify runtime behavior. Offline artifacts alone do not complete the goal.

## Current evidence

- Engine stale packed-map mount resolved to a missing ZIP. Rebound to existing unpacked map; map loaded successfully. Persistent mod DB now records the unpacked path using the manager's own activation/persistence path; disk record rechecked.
- Fresh Scintilla GT3 is loaded; physics paused for stationary survey.
- Engine exported all 12 collision details, 853446 triangles. Material groups identify asphalt, curb, grass, astroturf and Karussell.
- Coordinate conversion confirmed at 84 live collision probes: no misses; maximum height error 0.00003014m.
- Physical corridor: 4161 sections, ~4.999m spacing, 20800.09m closed lap, no unresolved section. Barriers surveyed at .25/.6/1.1m heights to20m both sides, all4161 sections complete.
- Fresh engine vehicle dimensions: width2.232m, length4.710m, height1.1959m, node mass1202.40402kg.
- Durable source archive includes all survey records and a hashed world-space collision cache (14.65MB); cache reload verified.
- Capability:14986 screened samples across all6 selected runs. Aero residual coefficient0.00180555/m, per-run0.00167989–0.00183804/m, median residual1.19m/s². Observed tire demands remain lower bounds, not measured maxima.
- Periodic line minimizes actual curvature-squared integrated over actual arc length. Circle/finite-difference regressions verify objective/gradient. Converged;41601 dense samples at0.5m, zero violations of sampled car rectangle inflated by0.5m lateral allowance. Maximum spline height deviation2.29cm.124 wide-asphalt junction stations retain provisional navigation bounds.
- Candidate speed envelope built with bank, crest/compression, aero load, separate brake reserve and observed net engine force bins. Forward/backward solver converged in3 sweeps. Coast coverage is still inadequate: no candidate stations currently match the narrow third-gear coast calibration. Some predicted low-load states are outside settled recorded load evidence. These require further work, not an acceptance claim.
- Reports, CSV and rendered map are in reports/surface_model. No runtime model is enabled. Full goal remains active.

## Remaining acceptance work

1. Validate material-boundary extraction on synthetic gaps, overlapping triangles and Karussell; retain binary source hashes and durable survey assets.
2. Fit capability, inspect residuals and consistency; reject unsupported fits rather than converting them into invented grip.
3. Solve line with physical/barrier bounds, then dense footprint and curvature/steering checks including loop closure.
4. Build speed and pedal envelopes, compare to prior low-target cases and retained set-speed examples, render map/speed evidence.
5. Integrate accepted model into native planner and mission lifecycle with correct model/config/map matching and existing traffic/stop handling.
6. Validate fresh runtime setup, telemetry and focused segments, then full-lap pace/stability. Keep goal active until evidence covers the requested end state.

## November 22 rebuild

The isolated report is `reports/surface_model/pace_search_20261122`.
The road extraction reproduced every archived station from the original
collision triangles. The aero and friction refit uses the surviving
screened evidence. The common speed comparison keeps the archived
capability, drive, and coast bins.

Use `tools/build_gt3_surface_corridor.py` with the archived `sources`
directory and isolated `--output` and `--survey-output` paths.
`tools/fit_gt3_surface_capability.py --archived-evidence` rebuilds the
available fits into a separate capability report.
`tools/search_gt3_racing_line.py --output` tests pace weighting, checks
each swept footprint, and ranks the accepted lines with the calibrated
forward/backward solver. Locally faster sections can be blended and
screened again with `polish_local`. The final ranking keeps every
evaluated variant.

Use `tools/render_gt3_surface_model.py --report` for the selected
variant and `--reference reports/surface_model` to overlay the
archived envelope. Compile a candidate with
`tools/compile_gt3_surface_runtime.py --report` and an explicit
`--output` path. The runtime accepts surveyed candidates only after the
dense geometry audit and live map and vehicle checks. The compiled file
provides line geometry and force estimates to the native controller.
The modeled lap and the measured BeamNG lap have separate entries.
