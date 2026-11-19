# Capture checkpoint — 2026-11-07

User authorized Sol directly, no worker. User subsequently selected **stop capture and report baseline failures**. No conservative capture or tuning deployment was performed. No Git repository exists here.

Implemented vehicle physics sampler `lua/vehicle/extensions/gt3FullTelemetry.lua`, mission lifecycle integration, native planner read-only getter, authoritative flowgraph roster fix, and explicit stop suppression. Baseline files were saved before edits. No global ai.lua replacement or default grid/config change.

Final baseline run: `20261107T171908Z_805496`. Mission `gheo_nordschleife_2026/aiRace/001-Scintilla`. Scintilla player 77030 stayed stationary; AI 77093/77156/77219 ran. Four JSONL files in the BeamNG current user root have meta/sample/end records: 3,273 samples each, 25 Hz, about 130.9 simulation seconds. Nine of forty sectors observed. Two AI stranded in reverse with substantial damage before Aremberg. All simulation is paused; loggers and external polling stopped. Empty/validation runs are separate and must not be combined with this baseline.

External BeamNGpy connection failed. Working fallback: BeamNG 0.40 bundled MCP at http://127.0.0.1:29292/mcp, accessed through `tools/beamng_native_mcp.py`. Native get_vehicle polling records all four participants; polling began after green flag. The external emergency-stop tool failed because the bridge rejected the numeric vehicle ID; native pause_physics succeeded. No emergency braking input was applied by that failed call.

Artifacts: `reports/fulltelemetry/20261107T171908Z_805496/`. Raw capture files remain in BeamNG current. Live DecalRoad export `gt3_nordschleife_geometry_live.json` contains 8,823 edge samples; report has all 1,039 mission nodes and a 2m cubic spline. DecalRoad edges/camber are not collision-barrier surveys.

Important baseline semantics: staticFrictionCoef equals the scaled native AI grip estimate in this capture; divide by staticFrictionCoefMult for the unscaled coefficient. The getter on disk was subsequently corrected to the direct engine source. Tire temperatures are Celsius, converted from Kelvin. Acceleration is a kinematic velocity derivative (not specific force); baseline meta's gravity-excluded phrase is incorrect. timestamp is a simulated UTC anchor, not synchronized wall time. RUN_NOTES.json preserves these corrections without editing raw data.

Verification passed: test_fulltelemetry.py, test_native_governor.py (including authoritative roster and stop suppression), test_native_live_loader.py, LuaJIT compilation of changed modules. The analyzer executed on actual files. Baseline had zero malformed lines, duplicate/nonmonotonic timestamps, or wheel sampling errors; physics cadence was 0.0400000019 seconds. Later getter/source-label and stop-suppression changes were checked offline; no additional live pass was performed after the user requested stop.

Any continuation must preserve the stopped state until the user requests another pass. Proposed tuning remains unapplied and unvalidated. Thirty-one sectors lack driving evidence; do not claim a complete lap, ten measured rankings, or achieved stable GT3 race pace.
