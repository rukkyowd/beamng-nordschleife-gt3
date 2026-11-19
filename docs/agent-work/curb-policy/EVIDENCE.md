Status: the added 1.00m clearance and 1.50 safety overrides were reverted at the user's request on 2026-11-08. The three sectors again inherit the previous 0.50m clearance and 1.10 safety defaults. Historical evidence below is retained.

# Flugplatz/Kottenborn curb policy

Run 20261108T201237Z_407178 shows left wheels changing contact material IDs before the large slide. At82.00s/node146, FL load falls to15.62N while right rear load rises to13548.55N; both left wheels report material29, with right wheels still material10. At82.40s FL/RL contact depths are0.02/0.03m, RL slipRatio about-0.29; at82.80s vertical kinematic acceleration reaches5.65m/s2. Large body slip follows near83.20s. This supports surface/edge contact and asymmetric unloading as contributors. It does not identify material29 as curb without map-specific material verification or prove sole causality.

Added explicit1.00m native planner body clearance and1.50 safety distance for Flugplatz, Kottenborn and Schwedenkreuz. Existing global grip, aggression and speed targets are unchanged by this patch. This is an initial path-planning constraint, not a guarantee that estimated road edges coincide with the actual curb boundary. Needs physical curb/white-line geometry mapping, wheel-contact classification and live validation. Do not claim faster pace or successful curb avoidance yet.

Speed should be recovered through a better asphalt line and smoother entry/exit, not by treating all curbs as valid track limits or simply raising aggression. Kerb allowances must be per-side/per-corner and validated against this map's actual collision surfaces. No game launched for this offline patch.
