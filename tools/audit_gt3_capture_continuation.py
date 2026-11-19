"""Audit a resumed capture without treating its context uptime as a race clock."""
import argparse
import json
import math
from pathlib import Path
from watch_gt3_surface_check import tail_sample


def first_sample(path):
    for line in path.open():
        try:
            row = json.loads(line)
        except ValueError:
            continue
        if row.get('type') == 'sample':
            return row
    raise ValueError(f'No samples: {path}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('link', type=Path)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    link = json.loads(args.link.read_text())
    user = Path.home() / 'AppData/Local/BeamNG/BeamNG.drive/current'
    vehicles = []
    for vid in link['ids']:
        old = tail_sample(user / f"gt3_fulltelemetry_{link['previousRun']}_veh_{vid}.jsonl")
        new = first_sample(user / f"gt3_fulltelemetry_{link['newRun']}_veh_{vid}.jsonl")
        assert old and new
        delta = [b-a for a, b in zip(old['posXYZ'], new['posXYZ'])]
        velocity = [(a+b)*.5 for a, b in zip(old['velXYZ'], new['velXYZ'])]
        speed_sq = sum(v*v for v in velocity)
        motion_gap = sum(x*v for x, v in zip(delta, velocity))/speed_sq if speed_sq > 1 else None
        # updateFullTelemetry increments fullTelemetryClock only while logging.
        # Its historical missionSimTime field therefore excludes the stop gap.
        context_gap = link['raceClockAtResume'] - old['missionSimTime']
        vehicles.append(dict(vehicleId=vid, oldLastSimTime=old['simTime'],
            oldLastContextUptime=old['missionSimTime'], newFirstSimTime=new['simTime'],
            worldPositionGapM=math.sqrt(sum(x*x for x in delta)),
            approximateMotionGapSeconds=motion_gap,
            raceClockAtResumeMinusOldContextSeconds=context_gap,
            oldEngineDamage=old.get('engineDamageSum'), newEngineDamage=new.get('engineDamageSum'),
            sameControllerRevision=old.get('nativeControllerRevision') == new.get('nativeControllerRevision')))
    result = dict(previousRun=link['previousRun'], newRun=link['newRun'], vehicles=vehicles,
        continuousTelemetryProven=False,
        firstLapStrictCleanTelemetryProven=False,
        usableScope='Uninterrupted complete laps between two finish crossings inside the new segment remain usable.',
        clockFinding='Historical missionSimTime is logging context uptime; it stops while fullTelemetrySuppressed is true and cannot prove cross-segment clock continuity.',
        motionEstimate='Position/mean-velocity estimate is a diagnostic, not an exact clock or evidence of teleportation.')
    args.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps(result, indent=2))
