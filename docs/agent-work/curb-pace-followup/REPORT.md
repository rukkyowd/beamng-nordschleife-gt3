# Native steering and speed follow-up — November 6, 2026

User supplied straight-line braking and inside-curb screenshots, then requested continuation. Direct Sol implementation; no workers.

## Evidence and diagnosis

The current game log confirms the previous change is loaded: nodes 93–117 still use aggression 1.09 because the governor identified the entire sector by its “Crest” name. At node 118 the value changes to 1.31. The UI's Risk value is the native aggression demand, not a measured probability of a crash.

The installed Peregrinus native AI supports Back and ForwBack speed solvers. Its forward pass propagates a low local plan-node speed into later nodes, independently of available straight-road acceleration demand. A regression executes these actual production solver functions to demonstrate the extra forward limitation and verifies the backward solver still enforces stopping and traffic constraints. This establishes solver behavior, not the exact cause of the 71% braking in the screenshot; that requires a live trace at that location.

Previously, the governor adjusted Peregrinus margin settings but could not enforce an explicit physical curb reserve in both native planning paths. A legal lookahead endpoint also does not guarantee the sightline stays inside a curved road. Synthetic mirrored bend tests reproduce that distinction.

## Changes

- Nodes 93–117 and Döttinger Höhe request aggression 1.65. Other ordinary sectors add 0.28 to their previous base values, capped at 1.50. Only the explicitly named jump retains the small increase and reduced grip allowance. The whole-approach Crest exception is removed.
- Select Back instead of ForwBack. Do not force a global Set speed, override pedals or remove traffic checks. Clear inherited speed mode/value only at launch/reset.
- New mod-local lua/vehicle/ai.lua preserves the installed Peregrinus v014 native AI and adds small opt-in hooks. No game-install or other-mod files were edited. Native-ai.diff records all differences against the captured upstream copy.
- Only mission race participants receive gt3RaceEnabled=true. Both smoothers reserve half the actual vehicle width plus 0.50 m beyond the body, or 0.75 m in curb-heavy sectors. Narrow-road inverted bounds are collapsed for opted-in vehicles. Disabled participants keep the previous native margins and target behavior.
- The final steering target is clamped against original local road centres. If its lookahead chord crosses the inside road margin, the guard tries a shorter forward point on the same plan. This does not claim a collision-free path in every situation; if no candidate is feasible, native recovery/avoidance remains responsible.
- Two-second diagnostic logs identify speed, native target, geometry/traffic targets, curvature, crest curvature, measured grip, target correction and pedals. A runtime version marker warns when another AI mod wins the virtual-file override. Opt-in state is cleared at mission stop.
- Race-node aggression/turn-force custom fields stay synchronized with the governor.

## Verification and remaining acceptance

Passed: python tools/test_native_governor.py (1,039 real nodes, synchronized custom fields, approach/jump tuning, launch/reset/stop and fallback APIs); python tools/test_native_road_guard.py (full native AI LuaJIT compilation, opt-in behavior, both curb sides, narrow roads, inside-curb sightline shortening, diagnostics and actual native speed solvers).

The GELua bridge authenticated against BeamNG 0.40.3. BeamNGpy remained disconnected. Computer-use inspection observed the running race; the console did not accept the diagnostic text, so no route dump or pedal explanation was obtained. User input was subsequently detected and UI automation stopped. No live source reload, restarted mission, comparative lap or post-change curb-driving acceptance is claimed.

Restart BeamNG and start the mission again: editing the native AI module does not replace the module already loaded by existing vehicles. Check for GT3-NativeTrace logs, and no “Road guard unavailable” warning. The native override must win over the duplicate virtual path in the Peregrinus mod. This is tied to the installed v014/BeamNG 0.40 source and should be rebased if that AI mod updates.

Road boundaries are AI-map estimates; this still does not detect individual raised curb mesh heights. Changes are saved in the current unpacked mod. Originals are in baseline.zip; the folder is not a Git checkout.
