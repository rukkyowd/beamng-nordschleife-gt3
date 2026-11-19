# First stability tuning pass

Implemented directly with Sol, no worker. Baseline script and path metadata are preserved in baseline/. Source evidence: full-lap run 20261107T180036Z_462458, mixed UI speed experiment.

Six sectors now have explicit effective aggression/turn-force overrides and a longer minimum curvature lookahead. Other sectors, vehicle physics, grip multipliers and straight-line pace are unchanged. Pathnode aggression/turn-force metadata was synchronized with the governor so they cannot request conflicting settings.

| Sector | Effective aggression | Effective turn force | Base kv | Minimum demanded kv |
|---|---:|---:|---:|---:|
| T13 | 1.28 | 1.90 | 0.65 | 0.60 |
| Nordkehre | 1.22 | 1.95 | 0.62 | 0.60 |
| Kallenhard | 1.26 | 2.00 | 0.63 | 0.60 |
| Mutkurve | 1.32 | 2.10 | 0.65 | 0.60 |
| Eiskurve | 1.24 | 1.95 | 0.64 | 0.60 |
| Pflanzgarten 2 | 1.30 | 2.05 | 0.64 | 0.60 |

Existing per-node kv rate limits remain; entering a sector may take several node crossings to reach its new floor. The hypothesis is to reduce abrupt lateral demand and avoid shortening the sightline through the recorded slide locations. This does not establish that the original slides were solely governor defects; several followed speed-control transitions.

Live verification run: 20261107T182622Z_2008668. Correct tuned parameters were observed in game. Before a speed-control intervention, moving-body-slip maxima were 8.05 degrees at T13 and 1.85 degrees at Nordkehre, versus about 85.6 and 84.2 degrees in the mixed full-lap source. This opening-sector improvement is encouraging but is not a controlled lap-time comparison.

At 59.76 simulation seconds, near node 93, speed mode changed to set with a requested 1000 km/h. The normal-mode validation monitor stopped and preserved this as a confounded run. It did not override the new setting or stop the simulator. No full-lap stability or pace improvement is claimed. The next clean validation must keep route speed mode off for the whole lap. Driver handover/braking algorithms were not changed without sufficient causal evidence.

Tests: fulltelemetry sampler, native governor over all 1039 nodes, and live-loader isolation passed. The tuning remains an initial candidate pending an uninterrupted normal-planning lap.
