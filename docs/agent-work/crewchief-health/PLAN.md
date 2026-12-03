# Crew Chief vehicle health

## First milestone

Make automatic damage alerts and the manual health query use the same fresh
Scintilla health snapshot. Preserve the current intercom, mute and broadcast
behavior, input bindings, and race and spotter calls. Revisit race strategy and
coaching after the health path has passed in-game checks.

The current UI reduces generic damage data to one numeric field and infers the
damage type from its name. Both the query and the automatic call can mislabel
wheel damage as a puncture. The query can also play a clean-car response with
no usable data. The shared safety rule can lose a damage transition when a flag
wins the same update.

## Phase 1 — Vehicle reading through radio playback

1. Trace the existing player vehicle-to-GE telemetry and reset hooks. Use
   vehicle-side observations, including the per-wheel deflation and breakage
   fields already used by nativeRaceHealth.lua. Keep the source contract explicit.
   Carry player vehicle ID, reset generation, and sample time (or GE receive
   time with stale queued samples rejected). Accept only the current vehicle
   and generation. Record LF, RF, LR, RR independently with separate deflated
   and broken values. Keep temperatures separate from failures. Use tri-state
   observations for tracked components, with unknown retained when a source
   cannot establish condition. Add suspension and aero diagnoses only when a
   live sample supports the mapping. An aggregate impact signal can support a
   generic contact call when a threshold is calibrated.
2. Normalize once and consume the same snapshot from the automatic damage
   rules and manual query, including any active fallback path. Expire samples
   promptly, and clear pending and reported faults on reset, repair, and
   vehicle switch. Say puncture only from confirmed deflation. Use independent
   wheel damage and brake heat lines. Give the query an honest unavailable or
   partial-coverage response when needed. Check the text and audio for each
   reused clip, and avoid external voice generation.
3. Collect flag and damage events independently. Key pending incidents by
   vehicle, generation, fault and affected component. Revalidate before
   playback. Mark incidents heard when playback starts so a queued, expired
   or preempted call can be reconsidered while still relevant. Limit repeats
   and allow a new or worsening fault to register. Use the existing intercom
   queue, validation token, and playback acknowledgement where possible.
4. Exercise the actual directive and intercom entry points. Add focused
   fixtures for every puncture corner, broken wheel without deflation, two
   independent faults, hot brakes, clean and unavailable reads, concurrent
   yellow and damage, expiry before playback, and vehicle switch or repair.
   Run the existing Crew Chief JS and Lua checks relevant to touched paths.
   In BeamNG, capture the fault readings and call and clip outcome for clean
   running, light contact, punctures, broken wheel, heat, and reset or switch.
   Report any in-game rows that could not be verified.

## Execution checkpoint

The worktree is main at a4b37af with extensive pre-existing local changes,
including in the Crew Chief Lua, UI, docs, and tests. Snapshot the current
versions of the in-scope files outside the checkout before edits. Preserve
existing work and review against that snapshot. Use one Flash worker for the
full vertical bundle. Limit changes to Crew Chief UI, vehicle and GE health
telemetry and lifecycle integration, necessary audio entries, and focused
tests and documentation. Leave unrelated edits out of any commit.

The user selected Sol and direct implementation. The vehicle snapshot, shared
health query, and independently queued damage alerts are implemented. All
Crew Chief suites passed. A read-only BeamNG probe confirmed the four Scintilla
wheel names, false breakage and deflation flags on a clean car, and live brake
surface temperatures. Actual race playback and inflicted fault captures remain
to be verified. Aero and suspension diagnosis still need validated signals.
