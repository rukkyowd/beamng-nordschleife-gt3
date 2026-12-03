# Solo regression reference

Use `--single --standalone-solo --solo-pace-calibration` with the mission's `solo_pace_calibration.json`. This selects 18 Risk windows, three surveyed line repairs, and the recorded braking reserve and damping settings.

- Solo laps at 7:10.650 with zero added damage: `20261130T153932Z_168010428`, `20261130T155020Z_168658433`.
- Full-lap regression `20261201T172127Z_4398711` recorded 7:10.464 and zero added damage with the same calibration. Its official sectors were 151.250 s, 146.421 s, and 132.794 s. The comparison reference remains 7:10.650.
- Full-lap regression `20261203T031959Z_10117079` recorded 7:10.560 with zero added damage, 0.090 s faster than the comparison reference. Official sectors were 151.200 s, 146.650 s and 132.710 s.
- Consecutive laps at 7:10.650 and 7:13.400 with zero added damage: `20261130T160730Z_169688385`.
- Hatzenbach matched control: `20261130T162805Z_170923755` with start station 550 and 36 simulated seconds.
- Hatzenbach brake-preview trial: `20261130T162957Z_171035417`, adding `--solo-brake-lead-window 1345 1410 .035`. It saved 0.12 s of braking from 1345 to 1560 but lost 0.025 s and 6.7 cm of modeled clearance. Exclude it from the reference.
- Hatzenbach line trial: `20261130T163137Z_171135445`, using the same control settings plus `--hatzenbach-line`. From station 1200 to 1560 it gained 0.007 s and lost 0.117 m of minimum modeled clearance. From station 1345 to 1560 it lost 0.020 s. Exclude it from the reference.
- After the straight battle changes, solo replay `20261130T221134Z_6930158` used the original calibration hash and added zero damage. From station 600 to 1560 it took 23.755 s versus 23.676 s in the matched control. The minimum preferred-corridor margin was 0.110 m lower. This section capture does not replace the full-lap reference.

Capture settings and official timing are in the corresponding `reports/pace_stability_recovery/<run>/status.json` files.
