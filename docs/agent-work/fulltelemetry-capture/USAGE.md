# Reusing unified GT3 telemetry

The mission starts a per-vehicle JSONL capture at green flag at 25 Hz physics cadence, and flushes on staging, finish/fail screen, mission stop, and periodic intervals. A meta record documents channel units, source limitations, and configuration. Sampled planner/inputs may update only at vehicle graphics cadence, with age fields retained.

Files resolve through BeamNG virtual filesystem into `<BeamNG_current>/gt3_fulltelemetry_<runId>_veh_<id>.jsonl`; the manifest has the same prefix. Wheel temperatures are Celsius; unavailable channels are null. Raw wheel slip velocity/load comes from the wheel API, while slip ratios/angles use hub kinematics. Suspension travel and inactive bridge/critic fields remain unavailable. Kinematic body acceleration is distinct from accelerometer specific force. `timestamp` advances with simulation time from an integer-second UTC anchor; use simTime and dtSim for dynamics.

Start the actual mission normally with the intended opponent count. Do not infer participants from ambient or partially spawned vehicles. The runtime authoritative flowgraph roster controls enrollment; the human car is logged without control changes.

The native BeamNG 0.40 MCP server must already be enabled on its default loopback port for these helper commands:

```powershell
python tools/beamng_native_mcp.py get_vehicles
python tools/beamng_native_mcp.py run_lua --lua-file tools/export_gt3_geometry.lua
python tools/capture_gt3_external.py --output reports/fulltelemetry/external_RUN.jsonl --seconds 3600 --interval 5
python tools/analyze_fulltelemetry.py --run RUN --output reports/fulltelemetry/RUN
```

Stop the race/capture before final analysis so end records and checksums refer to immutable files. Explicit telemetry stop is suppressed until the next race launch. The native MCP helper is a generic client to the game's existing tool interface; it does not modify bridge allowlists or simulator security settings.

The analyzer produces full track geometry, PNG maps, sector CSV/JSON, event points, coverage/rate checks and a candidate Lua tuning table. It excludes finite planner speed sentinels above 360 km/h from pace rankings. Grip utilization is only a labeled AI-friction-demand proxy. Candidate settings require a comparative live validation run; they are not automatically applied.

Some sectors force effective aggression to 1.65 irrespective of base agg. Recommendation JSON shows both base and effective values; source safety/clearance fields are now honored when supplied. Dynamic curvature lookahead can further change effective kv.
