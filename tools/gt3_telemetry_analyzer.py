#!/usr/bin/env python3
"""Offline analyzer for gt3_slip_telemetry_*.jsonl captures.

Designed for before/after controller patches:

  python gt3_telemetry_analyzer.py --run 1783285221_1588609
  python gt3_telemetry_analyzer.py --before "old*.jsonl" --after "new*.jsonl"

Dependency-free on purpose. It streams JSONL line-by-line, so large fuel-run
logs are fine.
"""

from __future__ import annotations

import argparse
import csv
import glob
import json
import math
import statistics
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Iterable, Iterator


DEFAULT_BRIDGE_DIR = Path.home() / "AppData" / "Local" / "BeamNG" / "BeamNG.drive" / "current"
OVER_UNDER_SLIP_DEADBAND_DEG = 0.5
TURN_LIMIT = 0.18
BRAKE_LIMIT = 0.12
AGGRESSION_LIMIT = 0.06


def is_number(value: Any) -> bool:
    return isinstance(value, (int, float)) and math.isfinite(value)


def as_float(value: Any, default: float = 0.0) -> float:
    return float(value) if is_number(value) else default


def mean(values: list[float]) -> float | None:
    return statistics.fmean(values) if values else None


def percentile(values: list[float], pct: float) -> float | None:
    if not values:
        return None
    ordered = sorted(values)
    index = (len(ordered) - 1) * pct
    low = math.floor(index)
    high = math.ceil(index)
    if low == high:
        return ordered[low]
    return ordered[low] + (ordered[high] - ordered[low]) * (index - low)


def fmt(value: float | None, suffix: str = "") -> str:
    if value is None:
        return "n/a"
    return f"{value:.3f}{suffix}"


def expand_patterns(patterns: Iterable[str], bridge_dir: Path) -> list[Path]:
    paths: list[Path] = []
    for pattern in patterns:
        expanded = glob.glob(pattern)
        if not expanded:
            expanded = glob.glob(str(bridge_dir / pattern))
        if not expanded:
            candidate = Path(pattern)
            if candidate.exists():
                expanded = [str(candidate)]
        paths.extend(Path(p) for p in expanded)
    return sorted(set(paths))


def paths_for_run(run_id: str, bridge_dir: Path) -> list[Path]:
    return sorted(bridge_dir.glob(f"gt3_slip_telemetry_{run_id}_veh_*.jsonl"))


def iter_rows(paths: Iterable[Path]) -> Iterator[dict[str, Any]]:
    for path in paths:
        try:
            handle = path.open("r", encoding="utf-8")
        except OSError as exc:
            print(f"warning: could not open {path}: {exc}", file=sys.stderr)
            continue
        with handle:
            for line in handle:
                line = line.strip()
                if not line:
                    continue
                try:
                    row = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if not isinstance(row, dict) or row.get("type") == "meta":
                    continue
                yield row


@dataclass
class Bucket:
    rows: int = 0
    abs_slip_error: list[float] = field(default_factory=list)
    slip_error: list[float] = field(default_factory=list)
    body_slip_abs: list[float] = field(default_factory=list)
    target_slip_abs: list[float] = field(default_factory=list)
    yaw_error_abs: list[float] = field(default_factory=list)
    curvature_demand: list[float] = field(default_factory=list)
    progress_mps: list[float] = field(default_factory=list)
    progress_kph: list[float] = field(default_factory=list)
    abs_line_offset_m: list[float] = field(default_factory=list)
    line_offset_norm_abs: list[float] = field(default_factory=list)
    target_speed_error_kph: list[float] = field(default_factory=list)
    phase_speed_delta_kph: list[float] = field(default_factory=list)
    overslip_count: int = 0
    underslip_count: int = 0
    bridge_seen: int = 0
    bridge_apply: int = 0
    bridge_shadow: int = 0
    critic_shadow: int = 0
    critic_q: list[float] = field(default_factory=list)
    proposed_delta_turn: list[float] = field(default_factory=list)
    proposed_delta_brake: list[float] = field(default_factory=list)
    proposed_delta_aggression: list[float] = field(default_factory=list)
    critic_delta_turn: list[float] = field(default_factory=list)
    critic_delta_brake: list[float] = field(default_factory=list)
    critic_delta_aggression: list[float] = field(default_factory=list)
    delta_turn: list[float] = field(default_factory=list)
    delta_brake: list[float] = field(default_factory=list)
    delta_aggression: list[float] = field(default_factory=list)
    turn_sat: int = 0
    brake_sat: int = 0
    aggression_sat: int = 0

    def add(self, row: dict[str, Any]) -> None:
        self.rows += 1

        slip_error = row.get("slipErrorDeg")
        if is_number(slip_error):
            self.slip_error.append(float(slip_error))
            self.abs_slip_error.append(abs(float(slip_error)))

        body_mag = abs(as_float(row.get("bodySlipDeg")))
        target_mag = abs(as_float(row.get("targetSlipDeg")))
        self.body_slip_abs.append(body_mag)
        self.target_slip_abs.append(target_mag)
        if body_mag - target_mag > OVER_UNDER_SLIP_DEADBAND_DEG:
            self.overslip_count += 1
        if target_mag - body_mag > OVER_UNDER_SLIP_DEADBAND_DEG:
            self.underslip_count += 1

        if is_number(row.get("yawRateError")):
            self.yaw_error_abs.append(abs(float(row["yawRateError"])))
        if is_number(row.get("curvatureDemand")):
            self.curvature_demand.append(float(row["curvatureDemand"]))
        if is_number(row.get("progressMps")):
            self.progress_mps.append(float(row["progressMps"]))
        if is_number(row.get("progressKph")):
            self.progress_kph.append(float(row["progressKph"]))
        if is_number(row.get("absLineOffsetM")):
            self.abs_line_offset_m.append(float(row["absLineOffsetM"]))
        if is_number(row.get("lineOffsetNorm")):
            self.line_offset_norm_abs.append(abs(float(row["lineOffsetNorm"])))
        if is_number(row.get("targetSpeedErrorKph")):
            self.target_speed_error_kph.append(float(row["targetSpeedErrorKph"]))
        if is_number(row.get("phaseSpeedDeltaKph")):
            self.phase_speed_delta_kph.append(float(row["phaseSpeedDeltaKph"]))

        if "bridgeApply" in row:
            self.bridge_seen += 1
            if row.get("bridgeApply") is False:
                self.bridge_shadow += 1
            if row.get("criticShadow") is True:
                self.critic_shadow += 1
            critic_q = row.get("criticQ")
            if isinstance(critic_q, (int, float)) and is_number(critic_q):
                self.critic_q.append(float(critic_q))
            for key, bucket in (
                ("bridgeDeltaAggression", self.proposed_delta_aggression),
                ("bridgeDeltaTurnForce", self.proposed_delta_turn),
                ("bridgeDeltaBrake", self.proposed_delta_brake),
                ("criticDeltaAggression", self.critic_delta_aggression),
                ("criticDeltaTurnForce", self.critic_delta_turn),
                ("criticDeltaBrake", self.critic_delta_brake),
            ):
                value = row.get(key)
                if isinstance(value, (int, float)) and is_number(value):
                    bucket.append(value)
            if row.get("bridgeApply") is True:
                self.bridge_apply += 1
                self._add_action(row, "bridgeDeltaTurnForce", self.delta_turn, TURN_LIMIT, "turn")
                self._add_action(row, "bridgeDeltaBrake", self.delta_brake, BRAKE_LIMIT, "brake")
                self._add_action(row, "bridgeDeltaAggression", self.delta_aggression, AGGRESSION_LIMIT, "aggression")

    def _add_action(self, row: dict[str, Any], key: str, bucket: list[float], limit: float, kind: str) -> None:
        value = row.get(key)
        if not is_number(value):
            return
        value = float(value)
        bucket.append(value)
        if abs(value) >= limit * 0.985:
            if kind == "turn":
                self.turn_sat += 1
            elif kind == "brake":
                self.brake_sat += 1
            elif kind == "aggression":
                self.aggression_sat += 1

    def summary(self) -> dict[str, float | int | None]:
        return {
            "rows": self.rows,
            "mean_abs_slip_error": mean(self.abs_slip_error),
            "p95_abs_slip_error": percentile(self.abs_slip_error, 0.95),
            "mean_signed_slip_error": mean(self.slip_error),
            "mean_target_slip_abs": mean(self.target_slip_abs),
            "mean_body_slip_abs": mean(self.body_slip_abs),
            "mean_yaw_error_abs": mean(self.yaw_error_abs),
            "mean_curvature_demand": mean(self.curvature_demand),
            "mean_progress_mps": mean(self.progress_mps),
            "mean_progress_kph": mean(self.progress_kph),
            "mean_abs_line_offset_m": mean(self.abs_line_offset_m),
            "p95_abs_line_offset_m": percentile(self.abs_line_offset_m, 0.95),
            "mean_abs_line_offset_norm": mean(self.line_offset_norm_abs),
            "mean_target_speed_error_kph": mean(self.target_speed_error_kph),
            "mean_abs_target_speed_error_kph": mean([abs(v) for v in self.target_speed_error_kph]),
            "mean_phase_speed_delta_kph": mean(self.phase_speed_delta_kph),
            "overslip_freq": self.overslip_count / self.rows if self.rows else None,
            "underslip_freq": self.underslip_count / self.rows if self.rows else None,
            "bridge_apply_freq": self.bridge_apply / self.bridge_seen if self.bridge_seen else None,
            "bridge_shadow_freq": self.bridge_shadow / self.bridge_seen if self.bridge_seen else None,
            "critic_shadow_freq": self.critic_shadow / self.bridge_seen if self.bridge_seen else None,
            "mean_critic_q": mean(self.critic_q),
            "mean_delta_turn": mean(self.delta_turn),
            "mean_abs_delta_turn": mean([abs(v) for v in self.delta_turn]),
            "mean_delta_brake": mean(self.delta_brake),
            "mean_abs_delta_brake": mean([abs(v) for v in self.delta_brake]),
            "mean_abs_proposed_delta_turn": mean([abs(v) for v in self.proposed_delta_turn]),
            "mean_abs_proposed_delta_brake": mean([abs(v) for v in self.proposed_delta_brake]),
            "mean_abs_critic_delta_turn": mean([abs(v) for v in self.critic_delta_turn]),
            "mean_abs_critic_delta_brake": mean([abs(v) for v in self.critic_delta_brake]),
            "turn_saturation_freq": self.turn_sat / self.bridge_apply if self.bridge_apply else None,
            "brake_saturation_freq": self.brake_sat / self.bridge_apply if self.bridge_apply else None,
        }


@dataclass
class Report:
    label: str
    paths: list[Path]
    all_rows: Bucket = field(default_factory=Bucket)
    by_phase: dict[str, Bucket] = field(default_factory=dict)
    by_vehicle: dict[str, Bucket] = field(default_factory=dict)
    by_third: dict[str, Bucket] = field(default_factory=dict)


def compute_report(label: str, paths: list[Path]) -> Report:
    report = Report(label=label, paths=paths)
    rows = list(iter_rows(paths))
    total = len(rows)
    for index, row in enumerate(rows):
        phase = str(row.get("phase") or "unknown")
        veh_id = str(row.get("vehId") or "unknown")
        third = "early" if index < total / 3 else "middle" if index < total * 2 / 3 else "late"

        report.all_rows.add(row)
        report.by_phase.setdefault(phase, Bucket()).add(row)
        report.by_vehicle.setdefault(veh_id, Bucket()).add(row)
        report.by_third.setdefault(third, Bucket()).add(row)
    return report


def print_bucket_line(name: str, bucket: Bucket) -> None:
    s = bucket.summary()
    print(
        f"{name:>12} rows={s['rows']:>7} "
        f"avgErr={fmt(s['mean_abs_slip_error'], 'deg'):>9} "
        f"p95={fmt(s['p95_abs_slip_error'], 'deg'):>9} "
        f"signed={fmt(s['mean_signed_slip_error'], 'deg'):>9} "
        f"over={fmt_pct(s['overslip_freq']):>7} "
        f"under={fmt_pct(s['underslip_freq']):>7} "
        f"apply={fmt_pct(s['bridge_apply_freq']):>7} "
        f"shadow={fmt_pct(s['bridge_shadow_freq']):>7} "
        f"critic={fmt_pct(s['critic_shadow_freq']):>7} "
        f"prog={fmt(s['mean_progress_kph'], 'kph'):>9} "
        f"line={fmt(s['mean_abs_line_offset_m'], 'm'):>8} "
        f"spdErr={fmt(s['mean_abs_target_speed_error_kph'], 'kph'):>10} "
        f"turnSat={fmt_pct(s['turn_saturation_freq']):>7} "
        f"brakeSat={fmt_pct(s['brake_saturation_freq']):>7}"
    )


def fmt_pct(value: float | int | None) -> str:
    if value is None:
        return "n/a"
    return f"{float(value) * 100:.1f}%"


def print_report(report: Report) -> None:
    print(f"\n=== {report.label} ===")
    print(f"files: {len(report.paths)}")
    for path in report.paths:
        print(f"  {path}")

    print("\noverall:")
    print_bucket_line("all", report.all_rows)

    print("\nby phase:")
    for phase in sorted(report.by_phase):
        print_bucket_line(phase, report.by_phase[phase])

    print("\nby run third:")
    for third in ("early", "middle", "late"):
        if third in report.by_third:
            print_bucket_line(third, report.by_third[third])

    print("\nby vehicle:")
    for veh_id in sorted(report.by_vehicle):
        print_bucket_line(veh_id, report.by_vehicle[veh_id])

    print("\naction ranges when bridgeApply=true:")
    print_action_range("deltaTurnForce", report.all_rows.delta_turn)
    print_action_range("deltaBrake", report.all_rows.delta_brake)
    print_action_range("deltaAggression", report.all_rows.delta_aggression)

    print("\nproposed action ranges when bridge fields are present:")
    print_action_range("deltaTurnForce", report.all_rows.proposed_delta_turn)
    print_action_range("deltaBrake", report.all_rows.proposed_delta_brake)
    print_action_range("deltaAggression", report.all_rows.proposed_delta_aggression)

    print("\ncritic shadow proposal ranges:")
    print_action_range("criticDeltaTurnForce", report.all_rows.critic_delta_turn)
    print_action_range("criticDeltaBrake", report.all_rows.critic_delta_brake)
    print_action_range("criticDeltaAggression", report.all_rows.critic_delta_aggression)
    critic_q_mean = report.all_rows.summary()["mean_critic_q"]
    print(f"  criticQ mean: {fmt(critic_q_mean)}")

    s = report.all_rows.summary()
    print("\npace and racing-line summary:")
    print(f"  mean progress speed: {fmt(s['mean_progress_kph'], ' kph')} ({fmt(s['mean_progress_mps'], ' m/s')})")
    print(f"  mean abs line offset: {fmt(s['mean_abs_line_offset_m'], ' m')}  p95={fmt(s['p95_abs_line_offset_m'], ' m')}")
    print(f"  mean abs normalized line offset: {fmt(s['mean_abs_line_offset_norm'])}")
    print(f"  mean target speed error: {fmt(s['mean_target_speed_error_kph'], ' kph')}  abs={fmt(s['mean_abs_target_speed_error_kph'], ' kph')}")
    print(f"  mean phase speed delta: {fmt(s['mean_phase_speed_delta_kph'], ' kph')}")


def print_action_range(label: str, values: list[float]) -> None:
    if not values:
        print(f"  {label}: n/a")
        return
    print(
        f"  {label}: min={min(values):.4f} max={max(values):.4f} "
        f"mean={statistics.fmean(values):.4f} meanAbs={statistics.fmean([abs(v) for v in values]):.4f}"
    )


def compare_reports(before: Report, after: Report) -> None:
    print("\n=== before/after delta ===")
    compare_bucket("all", before.all_rows, after.all_rows)

    phases = sorted(set(before.by_phase) | set(after.by_phase))
    print("\nphase deltas:")
    for phase in phases:
        compare_bucket(phase, before.by_phase.get(phase, Bucket()), after.by_phase.get(phase, Bucket()))

    print("\nrun-third deltas:")
    for third in ("early", "middle", "late"):
        compare_bucket(third, before.by_third.get(third, Bucket()), after.by_third.get(third, Bucket()))


def compare_bucket(name: str, before: Bucket, after: Bucket) -> None:
    b = before.summary()
    a = after.summary()
    print(
        f"{name:>12} "
        f"avgErr {fmt_delta(b['mean_abs_slip_error'], a['mean_abs_slip_error'], 'deg')}  "
        f"p95 {fmt_delta(b['p95_abs_slip_error'], a['p95_abs_slip_error'], 'deg')}  "
        f"over {fmt_delta_pct(b['overslip_freq'], a['overslip_freq'])}  "
        f"under {fmt_delta_pct(b['underslip_freq'], a['underslip_freq'])}  "
        f"prog {fmt_delta(b['mean_progress_kph'], a['mean_progress_kph'], 'kph')}  "
        f"line {fmt_delta(b['mean_abs_line_offset_m'], a['mean_abs_line_offset_m'], 'm')}  "
        f"spdErr {fmt_delta(b['mean_abs_target_speed_error_kph'], a['mean_abs_target_speed_error_kph'], 'kph')}  "
        f"apply {fmt_delta_pct(b['bridge_apply_freq'], a['bridge_apply_freq'])}  "
        f"shadow {fmt_delta_pct(b['bridge_shadow_freq'], a['bridge_shadow_freq'])}  "
        f"critic {fmt_delta_pct(b['critic_shadow_freq'], a['critic_shadow_freq'])}"
    )


def fmt_delta(before: float | int | None, after: float | int | None, suffix: str = "") -> str:
    if before is None or after is None:
        return "n/a"
    delta = float(after) - float(before)
    return f"{float(before):.3f}->{float(after):.3f} ({delta:+.3f}{suffix})"


def fmt_delta_pct(before: float | int | None, after: float | int | None) -> str:
    if before is None or after is None:
        return "n/a"
    delta = (float(after) - float(before)) * 100
    return f"{float(before) * 100:.1f}%->{float(after) * 100:.1f}% ({delta:+.1f}pp)"


def write_csv(report: Report, path: Path) -> None:
    rows: list[dict[str, Any]] = []
    rows.append(row_for_bucket(report.label, "overall", "all", report.all_rows))
    for phase, bucket in sorted(report.by_phase.items()):
        rows.append(row_for_bucket(report.label, "phase", phase, bucket))
    for third in ("early", "middle", "late"):
        if third in report.by_third:
            rows.append(row_for_bucket(report.label, "third", third, report.by_third[third]))
    for veh_id, bucket in sorted(report.by_vehicle.items()):
        rows.append(row_for_bucket(report.label, "vehicle", veh_id, bucket))

    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0].keys()))
        writer.writeheader()
        writer.writerows(rows)


def row_for_bucket(label: str, group: str, name: str, bucket: Bucket) -> dict[str, Any]:
    s = bucket.summary()
    return {
        "label": label,
        "group": group,
        "name": name,
        **s,
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Analyze GT3 slip telemetry and compare before/after runs.")
    parser.add_argument("files", nargs="*", help="Telemetry JSONL files or glob patterns")
    parser.add_argument("--bridge-dir", type=Path, default=DEFAULT_BRIDGE_DIR)
    parser.add_argument("--run", help="Run id, e.g. 1783285221_1588609")
    parser.add_argument("--before", nargs="+", help="Before telemetry files/globs")
    parser.add_argument("--after", nargs="+", help="After telemetry files/globs")
    parser.add_argument("--csv", type=Path, help="Optional CSV summary output path. With compare mode, writes *_before.csv and *_after.csv")
    return parser.parse_args()


def main() -> int:
    args = parse_args()

    if args.before or args.after:
        if not args.before or not args.after:
            raise SystemExit("--before and --after must be provided together")
        before_paths = expand_patterns(args.before, args.bridge_dir)
        after_paths = expand_patterns(args.after, args.bridge_dir)
        if not before_paths:
            raise SystemExit("no before files matched")
        if not after_paths:
            raise SystemExit("no after files matched")

        before = compute_report("before", before_paths)
        after = compute_report("after", after_paths)
        print_report(before)
        print_report(after)
        compare_reports(before, after)
        if args.csv:
            write_csv(before, args.csv.with_name(args.csv.stem + "_before" + args.csv.suffix))
            write_csv(after, args.csv.with_name(args.csv.stem + "_after" + args.csv.suffix))
        return 0

    if args.run:
        paths = paths_for_run(args.run, args.bridge_dir)
    else:
        paths = expand_patterns(args.files or ["gt3_slip_telemetry_*.jsonl"], args.bridge_dir)
    if not paths:
        raise SystemExit("no telemetry files matched")

    report = compute_report(args.run or "telemetry", paths)
    print_report(report)
    if args.csv:
        write_csv(report, args.csv)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

