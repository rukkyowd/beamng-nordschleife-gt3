# WP3 brake-entry margin

The solo comparison uses the one-car rolling start, the default 1.04 grip reserve, the 25 Hz recorder and the unchanged 404.76 s surface model. The reference car used a +0.015 pace bias. The solo runner can apply that same bias to a different car through the existing validation parameter.

| Run ID | Preview trial | Pace bias | Official lap | Timed off-track samples | Added damage | Margin samples |
|---|---|---:|---:|---:|---:|---:|
| `20261205T063715Z_40547875` | Qualifying-control reference | +0.015 | 421.129512 s | 0 | 0 | — |
| `20261205T071450Z_42802875` | Backward profile capped at +2% | -0.0075 | DNF | 12 | 6639.52 | 0 |
| `20261205T071748Z_42980934` | Backward profile capped at +2% | +0.015 | DNF | 7 | 13480.97 | 0 |
| `20261205T072309Z_43301683` | Brake preview capped at +1% | +0.015 | DNF | 47 | 19179.22 | 0 |

Both +2% runs reached green and retired at Hatzenbach. The proposed margin never activated before either retirement. At station 1400 m the reference drove 112.2 km/h, versus 112.7 and 115.8 km/h in the two retirements. The first retired run was already outside the road-body envelope by station 1490 m. The second reached 11.2° of absolute body slip as early as station 1430 m, against 0.3° in the reference.

The subsequent trial caps the additional preview target at +1%. It trims only part of the actuator lookahead on a descending brake approach. The current speed plan and the binding corner ceiling remain the same. Live measured load and the forecast pavement envelope must support the margin. The preview keeps latency and pressure-build distance in reserve, including enough remaining deceleration to reach the binding corner. It withdraws the margin for traffic, slip, geometric transitions and the existing transient windows.

The +1% run recorded 38 negative road-body margin samples at Hatzenbach and nine at the Karussell. It retired at node 690 after 297.508 s on the mission clock. At station 13780 m the car was travelling 129.5 km/h with 14.9° of body slip and +1.65 m road-body margin. At 13800 m the margin had fallen to -3.19 m at 24.7° absolute slip. The aggregate damage channel remained at its starting value until the Karussell contact.

The 291.280 s timed portion of the +1% run included 65.12 s of applied brake across 90 applications, 44.91% full throttle and 9.40 s of coast. None of the trials had an official lap or an active WP3 sample. A measured brake-onset or lap-time improvement remains unverified. The clean 421.129512 s control lap remains the comparison for the 420.000 s interim gate and the 416.9028 s model-gap gate.

The offline fixture verifies a delayed pedal application under the same attack profile, the configured preview cap, unchanged current and corner targets, and immediate restoration of ordinary braking when a guard fails. A direct comparison against the controller with the WP3 branch removed matched all 69 stable command and plan rows exactly. The suite passed 78 checks.

## Run evidence

- [Reference result](../../../reports/solo-reference/attempt_20261205T063715Z_219404/result.json)
- [First +2% attempt](../../../reports/solo-reference/attempt_20261205T071450Z_140979/result.json)
- [Bias-matched +2% attempt](../../../reports/solo-reference/attempt_20261205T071748Z_274947/result.json)
- [Bias-matched +1% attempt](../../../reports/solo-reference/attempt_20261205T072308Z_957596/result.json), [partial brake census](../../../reports/solo-reference/attempt_20261205T072308Z_957596/partial_brake_census.json)
