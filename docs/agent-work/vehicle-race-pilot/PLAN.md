# Vehicle-local racing pilot: approved implementation contract

User specification: C:/Users/Paul/.codex/attachments/0fb2d006-8dc1-40a2-9475-86f7069f25e4/Pasted text.txt
Existing architecture reference: GT3_RACING_IMPLEMENTATION.md (supersede obsolete sections).

Objective: replace GE pedal planning with a standalone Vehicle Lua pilot, retain native steering, remove artificial profiles and expose accurate opponent telemetry.

Single dependency-ordered bundle: (1) capture baseline and inspect installed API/update ordering, (2) local geometry/physics/pedal controller and lifecycle, (3) orchestration/telemetry integration and profile/UI migration, (4) regression and available runtime verification. One Flash writer owns implementation, tests and documentation; Astra owns this contract and acceptance.

Architecture contracts:
- Vehicle Lua owns all per-tick pedal decisions and speed-dependent AI parameter updates. GE may send lifecycle, cached track geometry/configuration and global opponent snapshots; it must not serialize pedal decisions. Prefer controller/gt3RacePilot.lua if native ordering supports it; otherwise the explicitly permitted native vehicle extension. Report actual callback cadence/order; do not claim 2 kHz without proof.
- Preserve manual player control at every lifecycle boundary. Staged/countdown cars hold zero throttle, released at explicit green. Deactivation/reset/despawn/player takeover release owned overrides and restore accessible settings. No per-command actuation lease; stale optional traffic data must not masquerade as live cars.
- Use existing track ribbon with 450 m lookahead, grade/crest awareness and a friction ellipse. Separate dimensionless aero friction multiplier coefficient from acceleration coefficient (multiply by gravity as needed). Defaults use the provided 1.45-1.55 and 0.000035-0.000045 range without claiming it yields 2.5 at 200 km/h. Guard singular/nonpositive radius denominator and all nonfinite input.
- Implement requested flat-out, maintenance lift (0.75-0.85, zero brake), threshold and trail braking rules for feasible nominal cases. Future tighter corners must constrain the envelope even if a nearer sweeper exists. Explicitly handle gaps in supplied classification; imminent collision or invalid geometry must not force blind acceleration. Document any necessary emergency exception to nominal no-brake behavior.
- Native AI handles steering. Inspect installed public APIs before choosing an adapter for racing-line offsets. No fabricated setters, private-upvalue patching, or modifications to installed game files. Implement supported lateral/racecraft execution where available; expose truthful capability limits if no public API permits requested custom offsets. No artificial drafting force or guaranteed speed gains.
- Remove named legacy driver profiles and risk sliders from active code/scenario/UI wiring; retain physical calibration if useful. Migrate old configuration callers without silently retaining handicaps.
- HUD auto-selects a live nonplayer competing participant (moving or staged), clears orphaned/finished state, and shows zone, tactical state, friction utilization, speed km/h and mph, apex target, lateral G and commanded pedals. Clearly separate command from measured telemetry.

Ownership: active lua/, flowEditor/, gameplay/, relevant levels scenario JSON, ui/, settings/, tools/, GT3_RACING_IMPLEMENTATION.md and new worker report under this docs folder. Do not edit backup directories. No unrelated vehicle physics changes. No commits, pushes, deployment, provider changes or paid setup probes.

Baseline: workspace is not a Git repository. Before editing, preserve originals of changed files outside active runtime paths and record inventory/hashes plus created files, sufficient for actual diff review. Other user work must be preserved.

Verification: adapt tools/test_gt3_racing.py and Lua suites to execute actual implementation. Cover local-only actuation, AI setter guards, aero units, geometry edge cases, nominal lift/braking/trail cases, future tight corners, staged->green, player takeover, stale/orphaned opponent selection, reset/disable cleanup. Inspect real installed APIs when available. Use existing Python at C:/Users/Paul/AppData/Local/Programs/Python/Python313/python.exe. Live full-lap and exact corner-speed targets require real game evidence; never substitute offline stubs for these claims.

Completion report: changed-file inventory and baseline location, tests/commands/results, API evidence, all specification deviations and unverified live criteria; write WORKER_REPORT.md. Keep a checkpoint if blocked. No recursive delegation or orchestration skill invocation.

## Execution override and outcome

The user explicitly requested direct Astra implementation after the Flash route failed. The delegation mapping above is superseded. Work was implemented and verified directly; see CHECKPOINT.md and GT3_RACING_IMPLEMENTATION.md for passed offline checks and outstanding live/lateral-control requirements.
