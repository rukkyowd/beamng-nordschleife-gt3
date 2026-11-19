# Offline race pace and trail braking

Implemented directly with Sol, without workers or live passes, as requested.

Native race participants now shape their pedal requests before native ABS/TCS/slide controls. Light braking within 1 m/s of the speed envelope is capped at 12% demand; longitudinal pressure respects the remaining lateral friction budget. Brake release is limited to 3.5 pressure units per second during ordinary turn-in, with immediate release when accelerating beyond 1 m/s below target. Urgent overspeed over 3 m/s, native brake demands over 45%, stopping and traffic constraints preserve the native request. Full throttle is requested only over 8 m/s below the native target, below 65% lateral load utilization and below 0.10 lateral velocity ratio. Native downstream stability controls remain active.

No geometric speed limits were raised, no tire physics altered and no global Set speed applied. This increases acceleration demand and changes brake modulation; it is not a measured lap-time improvement or a fix for the unresolved lateral tracking instability. The observed tire-model racing mode was not changed. The new source is loaded on the next fresh mission vehicle; no live state was changed during this task.

Passed: test_native_road_guard.py (including test_native_race_pedals.lua), test_native_governor.py and test_native_live_loader.py. New cases cover straight acceleration, light trail pressure, gradual release, heavy braking preservation, traffic and slide safeguards. Originals are in baseline.zip.
