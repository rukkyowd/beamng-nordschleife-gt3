# Mission-entry repair checkpoint

User reported empty HUD, crash and slow AI on October 8. Direct Astra work only, per user's delegation override.

Evidence: beamng.log lines 1948-2006 identify the actual aiRace mission. That mission's stock constructor selects shared gameplay/missionTypes/aiRace/race.flow.json; previous implementation integrated only the separate custom scenario. Consequently the screenshot's empty participant list reflected missing registration, not merely a rendering failure. The crash and speed behavior cannot be attributed to a running pilot from that evidence.

Fixed: per-mission constructor getFgPath override, mission-local graph with native spawned-ID lifecycle adapter, six native custom-node forwarding wrappers. Preserved native route setup/progress/rewards, removed competing native skill/randomization parameter node only from the local graph. No installed game files changed. HUD redesigned with explicit connection/attachment/active states, telemetry timeout and refresh polling with teardown.

Passed: test_gt3_mission.py, test_gt3_racing.py, test_gt3_hud.js. Native mission source inspected for override mechanism, transition-stack IDs and activateRaceNode queue order. Baseline of affected existing files is baseline.zip here.

Live limitation: Lua bridge disconnected; simulator_connect with launch=false failed BNGDisconnectedError again. No in-game reload or live race verification. User must reload Lua and restart the mission so its cached graph is replaced. On-track speed, wall/collision avoidance and rendered HUD acceptance remain unverified; do not claim these solved merely from offline tests.

Latest correction: live log confirmed adapter ghost nodes because BeamNG discovers only *Node.lua. Renamed both lifecycle adapters and graph references. Added loader suffix regression. Captured stable mission human playerId, permitting Tab spectator selection of authorized opponents while excluding original human car. Vehicle-local tests verify continued actuation while watched and release upon native AI disable. All four current suites pass. Still no live post-fix attachment/pace/racing-line acceptance.
