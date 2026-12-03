# Station-level loss decomposition — 7:10.56 lap vs the 404.76 s model

Run `20261203T031959Z_10117079`, vehicle `181272`, controller 650101.
Official lap **430.560 s** (splits 151.20 / 146.65 / 132.71), model
`hedwigshoehe_margin` **404.758 s**, model hash `e5ecd4e5…` identical to the
`surfaceModelSourceHash` carried by every frame of the capture.

Analysed over the driven 20,740.2 m: actual **430.158 s**, model **405.862 s**,
difference **24.296 s**. The published pair (430.56 vs 404.76 = 25.80 s)
includes 1.5 s of lap-boundary and coverage difference (grid offset and the
frames after the finish line); the decomposition accounts for the 24.296 s.

Tool: `tools/analyze_gt3_station_losses.py`
Data: `reports/station_losses/20261203T031959Z_10117079/` (JSON + 100 m CSV)

```
python tools/analyze_gt3_station_losses.py \
  --capture gt3_fulltelemetry_20261203T031959Z_10117079_veh_181272.jsonl \
  --run 20261203T031959Z_10117079 --vehicle 181272 \
  --out reports/station_losses/20261203T031959Z_10117079
```

## Method

The driven arc is partitioned into launch, corner and straight zones, and each
zone is split with the exact identity

```
observed = dt_actual - dt_model = path + plan + exec
path = (ds_actual - ds_model) / v_actual
plan = ds_model * (1/v_target - 1/v_model)
exec = ds_model * (1/v_actual - 1/v_target)
```

Corner zones are split into entry / apex / exit windows that tile the zone, so
brake-onset, minimum-speed and exit-speed losses are **measured per window**,
not apportioned. Nothing is fitted; zone closure is 0.000 s.

## Result

| cause | seconds | share of 24.30 s |
| --- | ---: | ---: |
| target-speed error (plan vs envelope) | **−33.33** | −137% |
| exit-speed error | **+24.63** | +101% |
| brake-onset error | **+13.27** | +55% |
| straight-line execution | **+8.97** | +37% |
| minimum-speed error (apex) | **+7.16** | +29% |
| launch (standing start) | **+3.00** | +12% |
| lateral-path error | **+0.60** | +2% |
| **net** | **+24.30** | 100% |

Read the first two rows together: the controller's own target is **33.3 s
faster than the offline envelope** over the lap, and the car gives back
**57.0 s** against those targets (exit 24.6 + brake 13.3 + straight 9.0 +
apex 7.2 + launch 3.0), netting 24.3 s slower than the model.

The car tracks the surveyed line almost perfectly: extra distance is 0.6 s over
20.7 km.

## Where it goes wrong

Top corners by measured loss (components are execution at each window; planGain
is the target's own margin against the model, negative = target ahead):

| driven m | corner | total | path | brake | apex | exit | planGain | apex actual/model |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 11053–12271 | Kesselchen 3km Uphill Power | 2.86 | 0.14 | 3.72 | 0.36 | 0.00 | −1.35 | 74.9 / 94.1 |
| 720–2099 | Hatzenbach S-Curves | 2.37 | 0.01 | 1.90 | 0.86 | 1.36 | −1.77 | 88.2 / 100.2 |
| 6085–7266 | Metzgesfeld Flowing Curves | 1.86 | 0.02 | 1.19 | 1.04 | 1.07 | −1.46 | 91.4 / 102.4 |
| 16574–17637 | Sprunghuegel Airborne Jump | 1.76 | 0.03 | 1.17 | 0.89 | 1.45 | −1.79 | 87.2 / 102.2 |
| 4991–5870 | Fuchsroehre Compression Dip | 1.41 | 0.02 | 0.52 | 0.38 | 2.61 | −2.11 | 75.7 / 87.8 |
| 20443–20696 | Tiergarten 290km/h Braking | 1.14 | 0.00 | 0.05 | 0.04 | 0.09 | +0.96 | 96.3 / 168.2 |
| 3657–4473 | Aremberg Heavy Braking | 1.04 | −0.00 | 0.44 | 0.14 | 1.49 | −1.03 | 101.6 / 114.2 |
| 13465–13946 | Caracciola-Karussell | 0.90 | 0.03 | 0.88 | 0.07 | 0.00 | −0.08 | 127.7 / 130.9 |
| 7986–8733 | Wehrseifen Hairpin | 0.76 | 0.01 | 0.48 | 0.76 | 2.05 | −2.53 | 107.6 / 116.2 |
| 7311–7681 | Kallenhard Triple Right | 0.75 | 0.02 | 0.55 | 0.24 | 0.08 | −0.14 | 67.5 / 76.0 |

Brake onset against the model's brake start: Kesselchen −43 m, Nordkehre −58 m,
Aremberg −38 m, Metzgesfeld −34 m (braking earlier than the model);
Kallenhard +113 m, Hohe Acht +45 m (later). Sign is actual minus model.

Per 2 km, exit-speed error dominates everywhere except Kesselchen (entry) and
the flat Doettinger straight:

| km | total | dominant | plan | brake | apex | exit | straight | launch |
| --- | ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 0–2 | 5.88 | exit | −4.52 | 1.90 | 1.41 | 3.76 | 0.06 | 3.00 |
| 2–4 | 0.25 | straight | −2.14 | 0.01 | 0.06 | 1.10 | 1.23 | 0.00 |
| 4–6 | 2.34 | exit | −4.27 | 0.96 | 0.58 | 4.44 | 0.62 | 0.00 |
| 6–8 | 2.81 | exit | −3.06 | 1.74 | 1.34 | 2.68 | 0.07 | 0.00 |
| 8–10 | 1.09 | exit | −5.01 | 0.67 | 0.84 | 4.29 | 0.31 | 0.00 |
| 10–12 | 2.75 | brake | −3.83 | 3.73 | 0.37 | 0.02 | 2.31 | 0.00 |
| 12–14 | 3.09 | exit | −2.48 | 1.45 | 0.51 | 2.16 | 1.41 | 0.00 |
| 14–16 | 2.82 | exit | −3.22 | 1.59 | 1.04 | 2.91 | 0.45 | 0.00 |
| 16–18 | 2.81 | exit | −3.48 | 1.17 | 0.97 | 3.19 | 0.92 | 0.00 |
| 18–20 | −0.78 | straight | −2.05 | 0.00 | 0.00 | 0.00 | 1.27 | 0.00 |
| 20–22 | 1.24 | plan | +0.74 | 0.05 | 0.04 | 0.09 | 0.31 | 0.00 |

## Reading it

1. **Exit speed is the biggest single mechanism** (24.6 s, 43% of the 57.0 s of
   execution loss). Corner exit targets rise faster than the car can follow, and
   the deficit is still there 200–400 m later.
2. **Braking entry is second** (13.3 s) and is concentrated at Kesselchen,
   Hatzenbach, Metzgesfeld, Caracciola and Aremberg, where the car brakes
   earlier than the model and then runs below target through the entry.
3. **The apex is not the problem** (7.2 s) and neither is the line (0.6 s).
4. **Doettinger (18–20 km) is a genuine gain** of 0.78 s: the car beats the
   model there, which is why a single global "model is a lower bound" reading
   is wrong.
5. **The plan is 33.3 s optimistic.** Straight targets reach 284 km/h against a
   model ceiling near 275, and exit targets assume an acceleration the car does
   not deliver. The two terms must be read as a pair; a plan-only comparison
   would report the car as 33 s ahead.

## Limits

- `exec` is measured against the controller's own target. Where that target is
  unreachable, the shortfall lands in the phase that owns the window (mostly
  exit), so "exit-speed error" means "time lost on the way out of the corner",
  not "the driver braked too little".
- Corner zones are the model's braking runs plus an exit extension; adjacent
  zones merge when they overlap, so the label is the dominant telemetry sector
  in the zone.
- One lap, one vehicle. Run-to-run spread on this car was not measured here, so
  differences under ~0.5 s per corner are not established.
