# Pace and stability recovery — implementation contract

Objective: restore and improve the fast experimental Scintilla GT3 experience; eliminate repeated opening-barrier crashes, needless braking and coast, and power-on spins. Preserve legitimate braking and traction limits. A calculated 410.25-second envelope is not an achieved lap.

## Evidence and baseline
- User objective read from C:\Users\Paul\.codex\attachments\d38a2326-ef93-4281-9bcb-cfa14dc4240f\goal-objective.md.
- Workspace is not a Git repository. Before implementation, capture hashes and recoverable copies of every file to change. Preserve existing reports, telemetry, geometry archives, mission configuration, and unrelated work.
- reports/restored_experimental_650/README.md describes the restored experimental provider and exact archived coordinates, with reconstructed runtime wiring. Do not blindly restore over subsequent fixes.
- reports/run_review_20261111_lap/REVIEW.md records a clean 466-second lap and gravity/persistence projection corrections.
- reports/run_review_20261111_pace_v32/REVIEW.md records 431.8 seconds to node 972, no crash/spin; subsequent reserve/late-braking changes still require live verification. Reported expected gains are estimates.
- These historical reviews do not establish current runtime identity or the latest crash cause. Worker must inspect newest raw telemetry and actual loaded source/configuration.

## Architecture and constraints
Retain the existing nativeAi / nativeSurface650 / nativeCoastPlanner / nativeGripPlanner / mission architecture. User override: USE SOL NO FLASH WORKER. Sol directly owns discovery, implementation, regression tests, and live validation within lua/, mission scripts, relevant tools/tests, and a unique recovery report directory. No child agents. Do not rewrite the whole mod, invent power/grip multipliers, alter global tire settings, disable thermal simulation, or increase pace by deleting clearance and stability safeguards. No unrelated mod installation, router changes, paid probes, archive deletion, or automatic restoration of historical files.

Effective grip must account for actual per-wheel applied tire-mod state without double counting; getter-only friction is insufficient evidence. Mission settings must have explicit startup ownership before acceleration, survive native route rebuilds, preserve intentional UI overrides, and clear on stop. All speed interventions need observable reasons and binding future constraints; distinguish native pedals from guard interventions. Separate near/far path consistency and footprint tracking from force-budget accuracy. Use measured or appropriately bounded coast deceleration across speed/gear/grade, and avoid counting gravity twice. Corner/braking changes require force and tire-condition evidence, not arbitrary reserve removal.

## Dependency-ordered phase
1. Establish current runtime identity and latest-run failure evidence, archive baseline, reproduce opening failure with controlled fresh vehicles and matched tire conditions. Compare against the fast archived/restored baseline without overwriting accumulated lifecycle fixes.
2. Correct demonstrated startup, tire-input, path-tracking, throttle/stability, or intervention defects. Change line and force behavior independently where needed to isolate causality. Include regression cases for identified failure mechanisms, supported coast/brake decisions, route rebuild, and stop/restart lifecycle.
3. Validate isolated opening runs, then full lap and repeat lap with matched vehicle/tire configuration. Compare sector times, contacts, spins, actual tire paths, slip, axle load, throttle/coast/brake fractions, brake onsets, and limiting reasons. Preserve raw telemetry, commands, run IDs, source hashes and achieved times. Do not claim faster or stable based on offline tests alone.
4. Deliver default mission behavior that has passed the above, clear user instructions, and honest outstanding limitations. Expand later work only where evidence requires it.

Acceptance: no repeated opening-barrier collision; no uncontrolled power-on spin; demonstrable reduction in unjustified interventions with safe apex arrival; actual settings match mission request before launch; empirical grip source/fallback visible; clean full and repeat lap evidence with pace comparison. Stop simulator motion when perception/control is stale or a run loses control. Leave a checkpoint if live tools or simulator prevent required verification, and do not mark the overall objective complete.

## Execution prerequisite / checkpoint
2026-11-13: installed orchestrator doctor returned static-ready, root_model_observed=gpt-6.1-sol, worker=openrouter/deepseek-v4.1-flash through OpenRouter, role=astra_flash_builder, runtime_verified=false. User policy requires GPT-6 Astra root. No worker dispatched and no driving code changed. Resume in Astra, verify active root and existing route, dispatch this useful bundle through the native astra_flash_builder role, then review its actual patch and evidence in one batched acceptance pass. No additional paid routing smoke test.


2026-11-13 user override supersedes the earlier routing prerequisite: use Sol directly, no Flash worker. Direct implementation and live validation underway. Earlier root-model mismatch is resolved by explicit authorization. See CHECKPOINT.md for current evidence and exact continuation.
