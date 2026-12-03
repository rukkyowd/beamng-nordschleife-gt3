# Standalone GT3 battle implementation plan

## Target behavior

The Scintilla AI should launch in traffic, follow a stopped or moving car, choose and execute an overtake, carry a lane through a corner alongside another car, and merge after clearing it. Start with the Nordschleife mission and two Scintillas. Expand to full grids and car-specific behavior after the two-car scenarios pass. Use the experimental standalone controller under its existing activation conditions. Keep the existing `--no-battle` path available for comparison and recovery.

The current `--standalone-ai` runner enables the battle flag by default. The first-pass battle module sends a scalar offset and speed cap to a planner that follows the surveyed line. A single offset cannot describe a late apex or account for the curvature of a tight inside line. Current traffic handling can also discard a cap from a third car when a different car is alongside. Start by fixing those constraints and recording which controller actually drove each segment.

- [Runner and session settings](../../../tools/run_gt3_recovery_check.py)
- [Vehicle controller entry point](../../../lua/vehicle/gt3/nativeAi.lua)
- [Battle decisions](../../../lua/common/gt3/raceSoloBattle.lua)
- [Standalone trajectory and speed planning](../../../lua/common/gt3/raceSoloPlanner.lua)
- [Surveyed geometry and tire force budget](../../../lua/common/gt3/nativeSurface650.lua)

## Shared contracts

1. The vehicle adapter captures one opponent snapshot per update, with stable identity, simulation time, position, heading, velocity and dimensions. Establish a common front or center reference explicitly when converting world poses into footprints. Select the track branch using predicted progress, direction, height and prior association. Keep unwrapped station for ordering across the finish seam. Retain uncertainty for stopped, damaged, crossing or poorly projected cars in collision range.
2. The battle module owns intent and commitment. It proposes a maneuver and opponent ID. The planner owns the feasible path, speed envelope and input command. Pass the planner a named battle input containing traffic constraints and a selected path rather than extending the positional argument list. Represent no speed cap as nil and a required stop as zero.
3. A candidate path contains station-sampled pose, curvature, usable road bounds, speed ceiling and predicted arrival time. Build the speed envelope from curvature, grade, grip, braking and available drive on that path. Evaluate the entire vehicle footprint against the surveyed corridor and predicted opponent occupancy. Reuse surface projection, footprint and force-budget logic. Start within the existing tracking envelope and widen it only after verifying tracking and recovery at the new limits.
4. Every traffic constraint carries its source ID. Compare all applicable caps and keep the lowest speed. Relax a cap only when that specific vehicle is clear of the intended path. Check overlap continuously or inflate occupancy between samples so a fast crossing cannot disappear between checks.
5. Record ownership, decision, and fallback explicitly. When conditions degrade before overlap, replan a path behind the opponent. During overlap, preserve available lane space and shed speed before attempting a merge. For invalid geometry, unavailable controls or other hard planner failures, use the existing vehicle-level fallback and log the reason. Confirm handoff behavior during overlap and make reacquisition require stable inputs over several updates. Reset commitment on vehicle or session reset, retirement and loss of controller ownership.

## Phase 0 — Establish the comparison

**Files** — The recovery runner, existing battle fixture and vehicle diagnostics export.

Record paired runs with standalone battle, standalone with `--no-battle`, and the native baseline. Keep vehicle setup, route, grip, spawn order and starting gap comparable. Record simulation time and distinguish physics stalls from driver failures. Add a repeatable scenario setup for staged starts and rolling encounters with scripted lead-car speed changes. Record the exact configuration and command with each result.

**Accept when** each watched car reports who controlled it, what activated or blocked standalone, and whether the scenario completed. A native handoff before the pass cannot count as a standalone pass.

## Phase 1 — Follow, stop and restart

**Files** — `nativeAi.lua`, `raceSoloBattle.lua`, `raceSoloPlanner.lua`, and the battle and planner fixtures.

Keep follow constraints per opponent and use the strongest active one. Wire zero speed through the longitudinal controller to a stable brake hold with a deliberate release when the lead car opens a gap. Use the existing following model as the starting point. Add a short-horizon occupancy check using current closing speed, usable braking, current corner load and possible lead braking. Separate collision braking from normal gap control, and preserve the limits of the physical brake actuator.

**Accept when** a stopped leader produces a stop before contact, a moving leader can brake and pull away again, and an alongside or rearward car cannot erase the constraint from a third car ahead. Cover standing starts, restart chatter, repeated close-follow cycles, and false associations from nearby roads and overpasses.

## Phase 2 — Pass and merge on a straight

**Files** — The battle module, standalone planner, surveyed surface helpers and focused geometry fixtures.

Generate hold or follow, pass left, and pass right candidates. Smoothly connect each to the actual vehicle pose with bounded curvature and steering rate. Use a horizon long enough to verify braking, lateral transition and the next narrowing. Rank feasible paths by progress and exit speed, charging for reduced clearance, grip use, steering effort and lane changes. Keep the current feasible commitment unless the benefit of a change justifies it or the path becomes unsafe.

Track the opponent and side through preparation, commitment, overlap, clearance and merge. Begin merging once the rear of the passing car clears the other car’s front by a configurable margin and the merge path is free of other cars. Watch for two AI cars choosing the same opening and preserve already occupied lanes. Include cones, stopped traffic or a third car in occupancy when represented by the mission’s supported object feed.

**Accept when** both left and right passes work and produce one stable commitment. A pass into a narrowing section must abort before overlap or leave both cars a valid lane with speed reduced. Include three cars, lapped traffic, seam crossings and alternating spawn order.

## Phase 3 — GT3 entry and exit tactics

**Files** — The battle and standalone planners plus surface helpers where reuse requires it.

Add a late-apex exit candidate that trades entry time for exit speed and predicts the run through the next passing opportunity. Compare it over the same downstream station as follow and ordinary pass, including the time spent off-line. Pull out only when the run has a usable gap and the passing lane is free. Use measured acceleration and wheel slip in selection. Introduce an inside braking candidate later in this phase. Require overlap before turn-in, viable braking with simultaneous lateral load, and exit room for both cars. Give the brake and tire controllers the candidate’s force and speed demands so they can blend braking into rotation and roll back into power as steering unwinds.

Add smooth pavement first. Consider the existing surveyed exit kerbs only after the path passes with their verified geometry, footprint clearance and usable load margin. The kerb screen already encodes allowed extra width. Preserve event track limits in those candidates.

**Accept when** the late-apex line creates a measured exit-speed advantage and converts it into a clean pass in a repeatable encounter. Include a case where following wins, a valid inside pass, a rejected late dive and a side-by-side corner where neither car loses its reserved lane. Compare added path curvature, demanded tire force and speed error against the plan.

## Phase 4 — Defense, yielding and full grids

Allow a single early defensive move when the approaching car can plausibly attack, the lane is available and the tighter entry and exit are feasible. Lock defensive direction through braking. Give the attacker a lane while alongside and confirm a clear path before returning to the preferred line. Model a switchback with the same late-apex candidate and clearance rules. Reuse mission race-control signals where available for yellow zones, blue-flag yielding, retirement and disabled vehicles. Keep collision response independent of tactical intent so it works in every mode.

Move from two cars to three, then six or more. Cover two-wide starts, double overlap, two attackers targeting one opening, a restart after a spin, and mixed pace groups. Cache track projections and path samples where useful, cap path candidates, and increase the number of validated opponents based on occupancy and time to conflict rather than nearest distance alone. Measure frame and planner cost on the target machine.

**Accept when** defensive moves happen early, overlap preserves space, flag and disabled-car behavior works with the mission’s actual signals, and multi-car runs meet a performance budget fixed from the Phase 0 baseline.

## Phase 5 — Draft, dirty air, vehicle differences and cockpit controls

1. Measure straight-line acceleration at matched throttle, speed, gear and position in clean air and behind another car. Use observed closing speed to time pulling out in the meantime. If wake changes straight-line performance in BeamNG, calibrate the planning estimate against it. In fast corners, measure steering demand, load and attainable lateral acceleration with the same controls before adding any wake grip term. A tactical pace heuristic or UI draft indicator is insufficient calibration for vehicle physics.
2. Derive car differences from measured braking, rotation, exit acceleration, tire condition and available power by gear. Begin with same-car pace, tire and setup variation. Add mixed vehicles when profiles are available. Let the planner exploit measured advantages by corner and speed rather than assigning an advantage solely from engine layout.
3. Inventory which brake bias, ABS, TC and engine-map controls the vehicle exposes with reliable readback. Calibrate each valid setting separately. Only add automatic adjustment where a repeatable test shows a useful gain or stability benefit. Change settings at stable points with dwell time and bounds, record the commanded and actual values, and reset them with the session. Keep setup fixed if there is no validated adjustment path.

**Accept when** each enabled effect improves prediction or repeatable race behavior and retains the earlier collision, clearance and drivability results.

## Verification and rollout

- **Fixtures** — Extend `python tools/test_race_solo_battle.py` and `python tools/test_race_solo_planner.py` for the phase behaviors. Use `python tools/test_gt3_racecraft_policy.py` for compatibility with shared primitives and `python tools/test_gt3_session_authority.py` for ownership and configuration regressions.
- **Live comparison** — Start from `python tools/run_gt3_recovery_check.py --standalone-ai --seconds 500 --laps 1` and its `--no-battle` counterpart. Set up exactly two cars total for the paired cases, and record spawn and ownership from telemetry. A valid run shows fresh physics samples, the target maneuver and the expected finish or scenario outcome.
- **Evidence** — Report contact events and damage separately, minimum predicted and measured clearance, off-track events, overlap and merge times, pass attempts and outcomes, exit speed at a fixed track station, brake and throttle demand, ownership changes, fallback reasons and planner time. Report solo lap and segment pace to detect clear-air regressions.
- **Release gates** — Require zero unintended contacts and off-track events in scripted acceptance scenarios across repeated runs and both spawn orders. Set clearance, timing and performance targets from baseline measurements before live tuning and report measured results against them. Keep the expanded behavior experimental until the full-grid scenarios pass. Update runner help and state documentation with the actual controller behavior and any enabled features.

The first implementation bundle is Phases 0 and 1 together. It owns snapshot and ownership reporting, per-opponent following constraints, stop and restart, and the two-car validation fixture. The next bundle begins once those contracts and tests are accepted. The existing workspace has in-progress changes. Use a single GPT-6 Sol agent for implementation, testing and review. Capture a scoped baseline before editing and preserve unrelated changes.

## Galgenkopf exit and close racing

Run matched exits, a faster chaser exit, and an off-line leader into Döttinger Höhe with the same Scintilla setup and both vehicle assignments. Compare the baseline with subsequent changes using gap, closing speed, drive authority, following cap, candidate rejection, planned and commanded lateral position, actual position, order changes and the existing safety channels. Require a clean pass and merge from a faster exit in both assignments, orderly matched exits and safe handling of a blocked lane.

Use the same surveyed passing path for geometry validation, steering and the speed envelope. Report road clearance, a target outside the controller's offset range, and inadequate room beside an opponent separately. Use measured acceleration and room before the next speed restriction when assessing a pull-out at low closing speed. Release only the relevant leader's following constraint once the lateral path permits it. Keep checking traffic through overlap and merge.

Compare forecast and actual acceleration at matched gaps, offsets, gears and inputs before treating any wake effect as physical. Keep a physical slipstream experiment separate with identical applicability to driver and AI cars.

Run six-car baselines and shuffled repeats with matched setups and small driver differences in braking, exit and fast-corner pace. First establish clean-air full-lap comparability and record time spent within one second of another car, pass attempts, completed clean passes away from the launch, number of different passers, contacts, departures and finishes. Set numeric gates from the observed baseline and repeat with the player in mid-pack when available. Verify Döttinger Höhe before extending to another surveyed section.

## Run evidence

- [Solo calibration and matched section checks](SOLO-BASELINE.md)
- [Paired baseline, following, stop and restart](PHASE-0-1.md)
- [Straight passing, merge, narrowing and three-car occupancy](PHASE-2.md)
- [Corner tactic trials and downstream comparison](PHASE-3.md)
- [Grid and race-control validation](PHASE-4.md)
- [Wake and driver-aid measurements](PHASE-5.md)
