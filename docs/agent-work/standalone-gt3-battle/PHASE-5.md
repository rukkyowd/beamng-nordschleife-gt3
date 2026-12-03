# Wake and driver-aid measurements

Straight and corner pairs use the same Scintilla configuration and surveyed line in BeamNG. The follower runs the standalone velocity planner with overtaking disabled. The validation leader stages 26 m ahead and follows the same line. The clean-air capture runs one Scintilla through the corresponding section. The analysis pairs station, speed, throttle, brake, steering, gear and line position, then uses 10 m station-block medians.

| Comparison | Captures | Measured difference in wake |
| --- | --- | --- |
| Döttinger Höhe | Clean `20261201T050806Z_2501312:163325`, follower `20261201T050856Z_2551182:169848`, leader `20261201T050856Z_2551182:169913` | 89 matched samples, 28 blocks. At a median bumper gap of 28.37 m, drag was 50.97 N lower and downforce 121.32 N lower. Median longitudinal acceleration was 0.207 m/s² higher. The station-block differences spanned −0.437 to +2.006 m/s². |
| Fast corner | Clean `20261201T051006Z_2621238:176402`, follower `20261201T051105Z_2679877:182955`, leader `20261201T051105Z_2679877:183020` | Two matched station blocks at an 18.50 m median bumper gap. Drag was 27.24 N lower and downforce 73 N lower. Lateral acceleration differences had both signs. |

The straight-line raw force differences largely disappeared after multiplying each matched clean-air force by the squared ratio of follower to clean-air speed. Median adjusted drag was 0.17 N higher and adjusted downforce 0.42 N lower. Their station-block ranges were −2.20 to +3.25 N and −17.29 to +22.08 N respectively. The matched acceleration difference changed sign across stations. At the corner, the same adjustment yielded 3.66 N higher drag and 4.77 N higher downforce across two blocks.

The planner uses measured closing speed. A matched repeat at other gaps and a held-out prediction check are pending. These measurements do not support a drag correction or corner grip correction.

The shorter-gap straight repeat `20261201T222021Z_14331753` matched 95 samples across 17 blocks against solo `20261201T050806Z_2501312`. At an 18.83 m median bumper gap it recorded 442 N less speed-adjusted drag and 1,117 N less speed-adjusted downforce. The matched longitudinal acceleration gain was 0.184 m/s² with block differences of both signs, from −1.775 to +1.267 m/s². At about 230 km/h the leader reported roughly 2,741 N of drag and the chaser 1,201 N. The run logs the same part configuration for both. There were no same-capture leader matches under the full station and input tolerances. The force reading needs a same-session clean-air capture and a role swap before it can support a calibrated forecast. The planner uses one resistance curve at all gaps while this difference is investigated.

Reanalysis of the fast-corner pair over stations 13704–14150, with both cars above 6 m/s² absolute lateral acceleration and gaps of 4–36 m, found 20 matches across 11 station blocks. At a 20.76 m median gap, the follower's median speed-adjusted downforce difference was +0.06 N, lateral acceleration difference was −0.037 m/s² and steering input differed by +0.003. Summed tire load was 507 N higher. A stricter cut at 8 m/s² had only six blocks and reversed the sign of the tire-load difference. The measurements support keeping the corner grip forecast unchanged until a repeat distinguishes a gap effect from tire-load variation.

`python tools/probe_gt3_driver_aids.py` verified each cockpit setting on parked Scintilla 202781. It restored TC 7, ABS 4 and engine map 1 after the probe.

| Aid | Readback |
| --- | --- |
| Traction control | Controller and dashboard matched all 11 commands from 0 through 10. |
| ABS | All four wheel slip targets changed, from 0.290 at 0 to 0.110 at 12 in steps of 0.015. |
| Engine map | At 0.80 input throttle, map 1 issued 0.80 and map 2 issued 0.44. |
| Brake bias | The cockpit action updates private setting and UI state. An actuator and setting readback are absent. Observed wheel torque capacities were 3,300 N⋅m per front and 2,200 N⋅m per rear. |

Automatic adjustments remain disabled while matched running tests of setting and tire variation are pending.


## Same-car reference repeatability

The clean-air leader in `20261201T161601Z_472058:38263` was compared with solo `20261130T153932Z_168010428:720681`. With matching gear, station within 2 m, speed within 0.8 m/s, and matched throttle, brake and steering, 6,128 unique samples matched. The median differences below use 20 m station blocks.

| Measured channel | Median difference, leader minus solo | 10th to 90th percentile |
| --- | --- | --- |
| Full-throttle longitudinal acceleration, gears 3–6 | +0.002, +0.009, +0.021 and −0.026 m/s² | Each gear spanned both signs |
| Longitudinal acceleration at ≥30% service brake | −0.268 m/s² | −1.646 to +1.049 m/s² |
| Absolute yaw rate in turns | +0.012 rad/s | −0.036 to +0.069 rad/s |
| Lowest per-wheel applied grip multiplier | +0.001 | −0.002 to +0.008 |

This tests repeatability of the same setup. The matched samples showed no median change in reported tire working temperature. Controlled setup and tire variation remain separate acceptance work. For the controlled map trials, record actual cockpit readback with `--single --standalone-solo --start-station 18400 --validation-engine-map 1 --seconds 18`, then repeat with map 2. The run fails if the requested map is absent from telemetry.

Use `--validation-tire-temp` with the same solo section to compare soaked 105 °C and 55 °C starts using the tire extension's temperature setting. The report checks all four tires and records the actual inner-layer temperature and applied grip before comparing speed or acceleration. The wake runner also accepts a staged `--wake-lead-offset`, and `compare_gt3_wake.py --lateral-gap` can restrict analysis to the actual lateral separation.

Both temperature captures passed four-wheel readback. The 105 °C run `20261201T224726Z_15957156` reported median applied grip 1.000. The 55 °C run `20261201T224848Z_16038921` reported 0.811 at the start. The cold car was 3.26 km/h slower at station 18500 and reached station 19000 0.560 s later at 242.18 versus 242.79 km/h. This verifies the tire input and launch effect for this setup. Braking and corner variation need separate evidence.

With a current clean reference, the reversed center-line wake run `20261201T225006Z_16117087` had only two exact matches at a 9.35 m median gap and remains under-sampled. The reversed offset run `20261201T225128Z_16199252` had 79 exact matches at a 11.99 m median gap and 1.51 m lateral separation. It reported 308 N less speed-adjusted drag, 790 N less downforce, 882 N less summed tire load and a 0.230 m/s² median acceleration increase. The six-car Tiergarten capture showed a larger downforce difference at race speed. Above 55 m/s, median reported downforce was 82.8% of the modeled clean force in the solo and 82.3% in the lead grid car. Three close followers reported medians of 35.3%, 52.5%, and 39.1%.

The opt-in `--measured-aero-preview` samples chassis downforce in traffic, normalizes it to the observed clean-air baseline and uses the filtered result in the standalone braking forecast and passing path checks. The planned braking envelope at station 20300 dropped from 284.3 to 249.2 km/h in offline replay at 48% aero. This trial uses measured load with no change to physical slipstream or the clean-air coefficient. Keep it experimental until repeated live runs prove the effect on braking and safety.

The six-car measured-aero trial `20261202T025326Z_528693` cleared the prior Tiergarten failure. All six recorded zero added damage and a positive road-body margin in stations 20150–20700. The minimum applied aero forecast scale in that window ranged from 0.988 to 1.000, so this was a clean passage with near-clean-air measurements. It does not establish that the new forecast prevented the earlier failure. The `wake-straight` fixture supports `--wake-start-station` to compare actual low-aero passages on the approach to Tiergarten under otherwise matched inputs.

On-track driver-aid validation accepts `--validation-abs` and `--validation-tc` for isolated solo trials, one setting per capture. Each records actual cockpit readback before attributing a change in braking, slip or exit speed to the selected aid.

The validation-only driver profiles keep the same Scintilla setup and solo calibration. Run each individually with `--single --standalone-solo --solo-pace-calibration --validation-driver-profile PROFILE --laps 1 --seconds 500`. `reference` uses the existing settings. `earlier-braking` adds 0.010 s to the brake preview for slower turns. `gentler-exit` limits throttle to 97.4% as a loaded corner unwinds. `fast-corner-reserve` reduces the lateral force target by 1% in a defined range of sustained fast corners. The runner records the active samples and official lap timing. These candidates still require full-lap pace, clearance and damage comparisons before a mixed grid.

The initial solo comparisons all completed with zero added damage. `reference` ran 430.609 s (`20261202T031624Z_1907124`), `earlier-braking` ran 430.724 s (`20261202T032448Z_2411185`), `gentler-exit` ran 429.854 s (`20261202T033317Z_2920084`) and `fast-corner-reserve` ran 430.774 s (`20261202T034118Z_3401084`). The 0.920 s spread is within one second. The three distinct controls reported 3,146, 2,142 and 3,186 active samples respectively. These are individual runs. The timing spread does not yet establish that the gentler exit is faster. The original solo reference is 430.650 s.

The Scintilla mission now selects these calibrated profiles by the roster's driver style for multi-car races. Attacker styles consider eligible passing openings from farther back and can cover earlier with a wider defensive line. Conservative styles choose a shorter attack range and delay cover. Consistent styles apply the measured gentler-exit throttle setting and make smaller defensive moves. Qualifiers use the reference pace profile. Grip, road margins, overlap, emergency braking and flag checks still gate each maneuver. A lone car retains its solo setup. The `--roster-driver-profiles` validation records the actual profile for each car without substituting a manually assigned profile.

Moving ABS and TC trials passed cockpit readback with zero added damage. ABS 4 (`20261202T030935Z_1498099`) and ABS 8 (`20261202T031059Z_1581920`) began the measured approach at 259.82 and 259.66 km/h. Between stations 20375 and 20690 the 90th percentile of maximum measured braking-wheel slip dropped from 0.0846 to 0.0712, with service brake time of 3.00 and 2.96 s. TC 1 (`20261202T031159Z_1642036`) and TC 7 (`20261202T031246Z_1688992`) recorded 5.389 and 5.374 s from stations 17900 to 18125. The 90th-percentile maximum positive wheel slip was 0.0552 and 0.0581. These single comparisons do not justify automatic adjustment.

Matched Tiergarten wake trials `20261202T031338Z_1740529` and `20261202T031503Z_1825784` both passed with zero damage or off-track samples. Their median reported gaps over stations 20330–20700 were 24.96 and 22.48 m. The measured-aero trial kept an applied factor of 1.000. This pair supplies a clean-air comparison. A repeat that sustains actual downforce loss into the braking approach remains outstanding.

In six-car run `20261202T061330Z_12537404`, three followers provided 41, 48 and 52 speed-, gear- and pedal-matched samples with median bumper gaps of 16.70, 16.76 and 24.92 m and lateral separation under 0.8 m. Median speed-adjusted drag differences were +0.46, −0.02 and −1.60 N. Downforce differences were +0.17, +3.12 and +0.27 N, while acceleration differences were −0.261, +0.055 and −0.146 m/s². The 5–15 m bin had up to 16 matched samples clustered near 14.8 m with no material aero difference. These Tiergarten approach matches give no basis for adding a drag credit at the sampled gaps. They leave shorter-gap braking verification open.

Closer Tiergarten wake repeats `20261202T064444Z_14411611` and `20261202T064620Z_14507857` both passed the bounded safety checks. Over stations 20330–20700 the chaser's median bumper gap fell from 18.07 to 12.81 m and the minimum fell from 5.89 to 3.94 m. The trial still applied an aero preview factor of 1.000 throughout that interval. The comparator found three and one strict matches using the respective leaders as clean-air controls, and two and zero with the accepted solo control. The observed brake times of 3.24 and 2.96 s therefore cannot be attributed to the aero forecast. Short-gap braking calibration remains open.

Physical telemetry shows changing tire condition during the clean-air leader’s lap. At 0.6 s the four tires reported 100% condition and a minimum applied grip multiplier of 0.995. At 230 s the minimum multiplier was 0.886, and by 420 s the lowest reported condition was 96.61%. The nominal working temperature stayed at 105 °C. The standalone force model already reads the applied grip multiplier. These observations describe a changing tire state within a lap, so station and input matching remain necessary before assigning any tire-specific performance advantage.


## Engine-map section trial

The same Scintilla configuration started at station 18400.657 for both maps. Race map `20261201T171947Z_4298625` recorded 461 in-window samples on map 1. Safety-car map `20261201T172038Z_4349507` recorded 486 on map 2. Both passed readback. Median applied throttle after two seconds was 1.00 and 0.55 respectively. At station 19000, map 1 reached 242.68 km/h at 14.337 s and map 2 reached 220.27 km/h at 15.700 s.

With matching gear, speed within 0.65 m/s, pitch within 0.035 rad and service brake below 3%, the median map 2 to map 1 acceleration ratio was 0.774 in second, 0.741 in third, 0.645 in fourth, and 0.611 in fifth. Those bins had 45, 56, 70 and 40 unique sample pairs. The planner’s tactical comparison already uses observed positive drive authority and tire grip. These measurements support verifying a setup-aware forecast in a repeat. Automatic cockpit adjustment and a dedicated engine-map model remain disabled.
