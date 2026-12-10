"""Add targetSpeedByCorridor to gt3_ai_model.json station samples.

This is intentionally additive: existing runtime readers can keep using
targetSpeedRange, while newer code can opt into corridor-specific speed bands.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path


CORRIDOR_FACTORS = {
    "normal": (1.0, 1.0, 1.0),
    "inside": (0.92, 0.94, 0.96),
    "outside": (0.96, 0.98, 1.0),
    "side_by_side_inside": (0.88, 0.91, 0.94),
    "side_by_side_outside": (0.84, 0.88, 0.92),
    "abort": (0.72, 0.76, 0.82),
}


def clamp(value: float, low: float, high: float) -> float:
    return max(low, min(high, value))


def rounded(value: float) -> int:
    return int(round(value))


def speed_band(base: dict[str, float], factors: tuple[float, float, float]) -> dict[str, int]:
    base_min = float(base.get("min") or base.get("ideal") or 60)
    base_ideal = float(base.get("ideal") or base_min)
    base_max = float(base.get("max") or max(base_ideal, base_min))
    low_f, ideal_f, high_f = factors

    out_min = rounded(clamp(base_min * low_f, 20, 260))
    out_ideal = rounded(clamp(base_ideal * ideal_f, out_min, 280))
    out_max = rounded(clamp(base_max * high_f, out_ideal, 320))
    return {"min": out_min, "ideal": out_ideal, "max": out_max}


def add_corridor_speeds(model: dict) -> int:
    changed = 0
    for sample in model.get("stationSamples", []):
        base = sample.get("targetSpeedRange")
        if not isinstance(base, dict):
            continue
        next_table = {
            name: speed_band(base, factors)
            for name, factors in CORRIDOR_FACTORS.items()
        }
        if sample.get("targetSpeedByCorridor") != next_table:
            sample["targetSpeedByCorridor"] = next_table
            changed += 1
    return changed


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "model",
        nargs="?",
        default="levels/gheo_nordschleife_2026/scenarios/gt3_ai_model.json",
        help="Path to gt3_ai_model.json",
    )
    parser.add_argument("--check", action="store_true", help="Validate only; do not write")
    args = parser.parse_args()

    path = Path(args.model)
    model = json.loads(path.read_text(encoding="utf-8"))
    changed = add_corridor_speeds(model)
    if not args.check:
        path.write_text(json.dumps(model, indent=2) + "\n", encoding="utf-8")
    print(f"targetSpeedByCorridor samples changed={changed} check={args.check}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
