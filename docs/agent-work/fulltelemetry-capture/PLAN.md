# Unified GT3 telemetry and Nordschleife capture

## Status: superseded by completed implementation and stopped baseline capture

The user subsequently authorized Sol with no worker. Implementation and a partial live baseline were completed, then capture was stopped at the user's explicit selection after AI failures. See [CHECKPOINT.md](CHECKPOINT.md) for final status and evidence. The preflight notes and original execution contract below are retained as planning history.

User requested mission `001-Scintilla`, level `gheo_nordschleife_2026`, one player plus three AI, >=20 Hz per-vehicle JSONL, full-lap capture and evidence-based sector recommendations.

2026-11-07 preflight:
- Workspace is an unpacked mod, not a Git repository. Preserve existing files with a scoped baseline backup before implementation.
- Installed orchestration doctor reports static-ready, OpenRouter `openrouter/deepseek-v4.1-flash`, native role `astra_flash_builder`, runtime routing unverified. Root observed as `gpt-6.1-sol`, incompatible with the user's Astra-root requirement. No worker dispatched and no settings changed.
- Lua bridge probe authenticated successfully, BeamNG 0.40.3.0.290897.
- BeamNGpy simulator connection with launch=false failed: `BNGDisconnectedError: Error connecting to BeamNG.tech.` Do not interpret the working Lua bridge as a working BeamNGpy scenario-control connection.
- Current mission info has racerCount=1, maxRacerCount=5, playerStartIndex=6, and conflicting description/start text. Explicitly verify actual runtime participants and arrange exactly 3 AI for this pass without permanently changing the user's default grid unless necessary and documented.
- script.lua defines 40 sector entries covering node indices 0..1038. getSectorTuning transforms base agg/tf/fric and derives safety/clearance. Capture both source and effective applied settings; recommendations must account for that transformation.

## Architecture contract

Use a vehicle-side sampler for authoritative physics, wheel channels, and native planner state, joined to timestamped mission/governor context. Prefer a single writer per vehicle to avoid duplicate/out-of-order append streams. Sample on advancing simulation time at >=20 Hz; never manufacture repeated frames to conceal a slow simulation/update rate. Buffer writes and flush periodically, at stop, restart, unload, and errors. Keep memory bounded and expose errors/dropped samples. Preserve existing telemetry consumers.

Output at BeamNG current user root: `gt3_fulltelemetry_<runId>_veh_<id>.jsonl`. First line is a versioned meta record containing mission, level, UTC run start, sample cadence, vehicle role/config, units, frame/sign conventions, channel sources and availability, initial governor configuration, and run ID. Samples must contain all requested channel names with explicit nulls and availability/reason metadata where unavailable. Sanitize NaN/Infinity into valid JSON. Include source timestamps/age for cross-VM context. Record dtSim and frameIndex with precise definitions. Never treat physics substeps, graphics frames, and mission updates as interchangeable.

Capture all requested identity, pose, velocity, controls, body acceleration, slip/yaw, tire/grip, AI, line/track, geometry, governor, and optional bridge/critic channels. Include suspension travel when a verified source exists. Use radians/sec for yaw, degrees for angles, meters and seconds unless field names specify otherwise. Validate coordinate signs using live observations. Do not substitute chassis acceleration for tire slip or invent tire temperatures. Distinguish measured, derived, unavailable, and optional/inactive channels. Road boundaries must derive from actual road geometry, not node radius alone; otherwise label estimates and missing geometry. Do not call grip-demand proxies measured available grip or utilization without an evidenced denominator.

## Dependency-ordered execution

1. Resume with Astra root, confirm the configured native Flash route, and baseline affected files. One Flash writer owns relevant mission script, nativeAi instrumentation, new vehicle logger, analysis tools, tests and its own report. Preserve unrelated content and backups. No recursive delegation. Worker performs discovery, implementation, debugging and targeted verification within this scope.
2. Validate JSONL schema, rate scheduling under variable dt/pause, lifecycle/flush, finite JSON, unavailable fields, sector mapping, and sample/context timing. Inspect actual patch and evidence in one Astra acceptance pass. Batch corrections once if needed.
3. Restore BeamNGpy connectivity using documented simulator configuration without bypassing tool gates. Use BeamNG MCP to load/start the actual mission; verify mission vs legacy-scenario support before claiming a load. If typed tools cannot launch gameplay missions, identify the supported fallback and record the limitation. Verify four Scintilla GT3 participants, logger headers, advancing timestamps, actual >=20 Hz cadence, and real wheel/AI channels before a full run.
4. Save periodic MCP vehicle_state observations for all four vehicles with poll timestamps and individual errors as a parallel external JSONL stream. Optional electrics/state/powertrain sensors may cross-check. Monitor progression and loss of control; obey MCP emergency-stop requirements. Record recoveries, resets, discontinuities, contacts and aborts. A restarted lap is a separate run, never continuous telemetry. Verify lap completion and coverage through all 1039 nodes for each AI, flush and preserve raw data plus integrity/coverage summary.
5. Produce a 3D track/racing-line artifact, road boundaries/width/elevation/camber with provenance, per-sector speed/braking/apex/throttle metrics, dynamics distributions, ten worst stability and ten pace-headroom rankings. Separate static track geometry from observed driven trajectory. Quantify missing coverage, sample cadence, invalid values and per-channel availability before analysis. Avoid drawing conclusions from absent/invalid channels.
6. Produce an updated proposed SECTOR_TUNINGS Lua artifact and report with per-sector evidence, confidence, exact base/effective parameter semantics, and rationales for agg/tf/kv/fric/safety/clearance. Preserve the captured baseline for reproducibility. Recommendations from one pass are candidates; faster/stable lap claims require a subsequent comparative validation run.

## Acceptance and handoff

Deliver raw per-vehicle files and meta, MCP cross-validation stream, run manifest/coverage and rate checks, reusable logger/analyzer, maps and sector metrics, evidence-backed tuning proposal, and a concise report distinguishing completed work from blockers. Never fabricate a lap, live measurements, missing channels, or model-routing verification. Current next action: switch this chat to the required Astra root or obtain an explicit user override allowing Sol orchestration; then execute phase 1. BeamNGpy connectivity remains an independent live-run prerequisite.
