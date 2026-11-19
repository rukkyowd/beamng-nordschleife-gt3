# Native governor curb clearance and pace — November 6, 2026

Implemented directly with Sol, without workers, as requested. Recent beamng.1.log confirms the active 001-Scintilla mission uses GT3-Governor; the October custom-pilot documentation is historical and its Lua files are absent from the active mod.

Changes:

- Raise sector aggression by 0.16, capped at 1.35; crests/jumps receive only 0.04. Increase steering path force by 0.25 except at crests/jumps. Native measured tire/surface grip still applies, with planner friction multipliers increased by 0.06 and capped at 1.08; crest/jump friction settings are preserved.
- Synchronize race.race.json aggression and turn-force custom fields so race-node callbacks cannot restore the older settings.
- Call exported Peregrinus clearance/offset setters, with stock-native API guards. Safety distance 1.1 normally and 1.5 in chicanes, S-curves and Karussell restores road-edge margin otherwise reduced by Peregrinus racing mode. Lateral offset range/scale reduced to 0.15/0.10.
- Remove duplicate conflicting curvature constants and tuning function, retaining the 1/metre curvature calibration and 0.50 minimum steering horizon.
- Clear inherited route-speed caps at launch/reset. Preserve avoidance and native slip assists.
- Fix lap-wrap search: nearby final nodes no longer prevent considering the first nodes.

This is road-edge/sector-based curb clearance, not sensing of curb mesh heights or an ability to distinguish safe painted curbs from sausage curbs. Accuracy depends on the map AI road boundaries. Increased clearance also influences Peregrinus traffic headway; live tuning may be needed. Native stock AI lacks the Peregrinus clearance setters, so that part is skipped there.

Validation: `python tools/test_native_governor.py` executes the production mission and queued vehicle commands with engine-boundary doubles. It passes across all 1,039 real nodes, checks node/governor consistency, pace/grip/horizon bounds, Wippermann clearance, jump grip reserve, lap wrap, reset, original-player reset exclusion and missing optional APIs. It is not a tire/suspension simulation or lap-time benchmark.

Both game bridges reported disconnected. No live driving, runtime reload, curb collision test or lap-time improvement is claimed. Reload game Lua and restart the mission to apply the changes. Originals are in baseline.zip beside this report. This workspace has no Git repository.
