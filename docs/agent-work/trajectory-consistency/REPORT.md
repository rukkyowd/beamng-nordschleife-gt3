# Trajectory consistency correction

Removed the post-planning target clamp and sightline shortening. They could shift the steering target by 22–23 m at speed without recomputing the native braking envelope. Road clearance remains enforced in both native smoothers before curvature/speed calculation. The compatibility entry point now leaves the native target unchanged, including for already-loaded instances after helper refresh.

Passed all three native governor, road guard and live loader suites. Mirrored regression verifies the native target remains unchanged. Authenticated GELua bridge accepted gt3RaceControl reload to refresh the stateless helper in active opponents. This does not restart a stopped participant or clear the previous emergency stop. A new Schwedenkreuz driving pass has not been performed; the previous failed run remains the latest live acceptance result. This corrects a demonstrated consistency defect, not a proven sole cause of the departure.
