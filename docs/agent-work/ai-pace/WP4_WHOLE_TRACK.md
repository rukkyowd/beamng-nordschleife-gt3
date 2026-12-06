# WP4 whole-track line

The attack profile evaluates smooth lateral offsets through the next bend during clear-air running. It uses the existing path sampler and force planner to compare exit speed and arrival time with the surveyed reference line. It verifies both ends of the car against the road footprint and screened kerbs at 0.5 m intervals. The accepted line leaves at least 0.15 m of forecast clearance plus 0.30 m of tracking reserve. The controller uses the ordinary speed envelope when the car falls behind that tracking allowance, while steering continues along the same continuous path. Traffic, race flags, slip recovery and retirement retain control in their existing cases.

The stable profile is the mission default. Eight stable commands and 61 plan rows matched the controller with WP4 removed. The attack profile uses the ordinary brake preview, with WP3 entry overspeed disabled. The surface model and its provider match the qualifying-control reference hashes. See [stable replay](../../../reports/wp4_whole_track/stable_replay.json).

## Solo attempts

The solo target is 420.000 s, followed by 416.9028 s for a 3% gap to the 404.76 s model. The reference is run `20261205T063715Z_40547875`, an official 421.129512 s with zero damage and off-track samples, 88.12 s of brake, and 46.88% full throttle. All WP4 solo runs used the same 1.04 reserve. The neutral-bias attempt changed the reference's +0.015 pace bias to 0. See [reference evidence](../../../reports/solo-reference/attempt_20261205T063715Z_219404/result.json).

| Run | Revision | Outcome | Timed off-track | Added damage | WP4 samples |
|---|---|---|---:|---:|---:|
| `20261205T073915Z_44268220` | 650107 | Aero attachment retirement, node 680 | 11 | 3,315.88 | 76 |
| `20261205T074931Z_44883864` | 650108 | Severe crash retirement, node 72 | 7 | 15,384.89 | 0 |
| `20261205T075222Z_45054708` | 650108 | Severe crash retirement, node 72 | 7 | 11,791.93 | 0 |
| `20261205T075408Z_45161192` | 650108 | Severe crash retirement, node 691 | 15 | 1,692.95 | 0 |

The first solo launch reached the garage before it was ready and created no recorder. It is recorded in [the launch error result](../../../reports/wp4_whole_track/solo/attempt_20261205T073904Z_539252/result.json).

650107 commanded a +0.852 m offset on the Karussell approach. At 13,490 m the car achieved +0.804 m against +0.752 m commanded. By 13,510 m its offset was +1.321 m and its speed was 206.2 km/h against 195.8 km/h in the reference. The worst tracking error reached 4.809 m. The partial lap used 61.80 s of brake in 87 applications and 45.95% full throttle. The comparison identified an excessive gain in the offset line's binding speed ceiling. See [attempt result](../../../reports/wp4_whole_track/solo/attempt_20261205T073914Z_186921/result.json), [station comparison](../../../reports/wp4_whole_track/solo/attempt_20261205T073914Z_186921/karussell_approach_comparison.json).

650108 extends the offset exclusion to the earlier Karussell braking approach, caps offset-line grip confidence at the value on the canonical path, and uses the ordinary speed envelope on tracking divergence. The +0.015 bias runs both retired at Hatzenbach with no WP4 offset or WP3 overspeed samples. They used 11.60 and 11.52 s of brake before retirement. See [first attempt](../../../reports/wp4_whole_track/solo/attempt_20261205T074931Z_167697/result.json), [matched retry](../../../reports/wp4_whole_track/solo/attempt_20261205T075221Z_994241/result.json).

The neutral-bias run cleared Hatzenbach, then retired at the banked Karussell with zero WP4 offset or WP3 overspeed samples. It used 64.48 s of brake in 89 applications over 289.20 timed seconds, with 45.06% full throttle. The reference remains the fastest verified solo. See [neutral-bias attempt](../../../reports/wp4_whole_track/solo/attempt_20261205T075407Z_841612/result.json).

## MEASURE 2 field

The matched field uses a three-car rolling start with the stock mission clock and two 25 Hz recorders plus one 5 Hz recorder. The comparison times are 432.950006 s for WP0 and 421.050006 s for MEASURE 1. The three field cars acknowledged `attack`, 650108, and a 1.04 reserve on the original survey. See [WP0 evidence](WP0_BASELINE.md), [MEASURE 1 evidence](../../../reports/wp1_wp2_measure1/attempt_20261205T065554Z_558008/result.json).

Run `20261205T080105Z_45577862` ended without a lap. Car 278226 retired with wheel failure and car 278096 retired after a severe crash. Car 278163 remained undamaged and in the race, with the collision brake holding it behind the stopped car at node 72 for approximately 41 simulation seconds. The mission returned to the garage after the last observation at 87.65 s. None of the cars recorded a WP4 offset. See [attempt result](../../../reports/wp4_whole_track/field/attempt_20261205T080105Z_000834/result.json), [last racing state and survivor census](../../../reports/wp4_whole_track/field/attempt_20261205T080105Z_000834/last_valid_state_assessment.json).

Run `20261205T080512Z_45824949` produced a **465.350007 s** official lap for car 285401. Its sectors were **189.800003 / 144.500002 / 131.050002 s**. It was 32.400000 s slower than WP0 and 44.300001 s slower than MEASURE 1. In sector one, it spent 39.20 s under 5 km/h at Hatzenbach node 72. Sectors two and three were 0.05 and 0.20 s slower than MEASURE 1. The two 25 Hz cars retired first. Car 285338 lost an aero attachment at node 73, and car 285271 failed to recover at node 848. See [official field result](../../../reports/wp4_whole_track/field/attempt_20261205T080512Z_254201/result.json), [matched comparison](../../../reports/wp4_whole_track/field/attempt_20261205T080512Z_254201/matched_field_comparison.json).

All 2,327 timed 5 Hz samples from car 285401 had body margin and aggregate damage coverage. They recorded zero off-track samples and zero added damage, with a minimum margin of +0.173271 m. The independent physics sample span was 465.400022 s, within one recorder interval of the mission time. Stock timing recorded 455.232768 s. The 5 Hz brake estimate was 127.8 s, including 85.6 s of trajectory braking and 38.6 s of battle stop hold. Full throttle was 41.96%. The recorder's 0.20 s interval limits short brake application counts. See [timed brake census](../../../reports/wp4_whole_track/field/attempt_20261205T080512Z_254201/timed_census_285401.json).

The revised controller recorded zero live offsets and zero overspeed samples in these attempts. It has a measured field lap and offline offset coverage, while a clean driven offset and a pace gain remain unverified. The 420.000 s solo gate and the 3% model gate remain open. See [offline tests](../../../reports/wp4_whole_track/checks.txt).
