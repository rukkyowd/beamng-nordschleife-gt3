"""Match the nine offline low-load cases to achieved telemetry, without certifying them."""
import argparse
import json
import hashlib
from pathlib import Path
import numpy as np
from scipy.spatial import cKDTree
from lupa.luajit21 import LuaRuntime


def audit(files):
    root = Path(__file__).resolve().parents[1]
    model = json.loads((root / 'reports/surface_model/speed_candidate.json').read_text())
    mass = model['vehicle']['nodeMassKg']
    threshold = model['acceptance']['minimumObservedSettledLoadG']
    stations = model['stations']
    tree = cKDTree(np.array([r['posXYZ'] for r in stations]))
    cases = {i: dict(stationM=r['stationM'], modeledSpeedKph=r['targetSpeedKph'],
                     modeledLoadG=r['predictedNormalLoadG'], observations=[])
             for i, r in enumerate(stations) if r['predictedNormalLoadG'] < threshold}
    profile_path=root/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json'
    profile=json.loads(profile_path.read_text())
    lua=LuaRuntime()
    runtime=lua.execute((root/'lua/common/gt3/nativeSurface650.lua').read_text())
    runtime.profile=lua.table_from(profile,recursive=True)
    for case in cases.values():
        index=min(range(len(profile['stations'])),key=lambda i:abs(profile['stations'][i]['s']-case['stationM']))
        sample=runtime.sample(index+1,0)
        speed=case['modeledSpeedKph']/3.6
        normal=(speed**2*sample.kN+9.80665*sample.up[3]
                +profile['downforceCoefficient']*min(speed**2,profile['calibratedMaxSpeedMps']**2))
        case['currentRuntimePredictedLoadGAtModeledSpeed']=normal/9.80665
    for file in files:
        readings = {i: [] for i in cases}
        with file.open(encoding='utf-8') as stream:
            for line in stream:
                row = json.loads(line)
                # The archived preferred spline tracks the vehicle front,
                # not its origin/CG. A ~2 m reference error can move a crest
                # sample into the adjacent 5 m station.
                if row.get('type') != 'sample' or not row.get('frontPosXYZ'):
                    continue
                distance, index = tree.query(row['frontPosXYZ'])
                if index not in cases or distance > 8:
                    continue
                wheels = row.get('wheels', [])
                loads = [w.get('downForce') for w in wheels]
                if len(loads) != 4 or any(v is None for v in loads):
                    continue
                if row.get('wheelDataAgeSim', 999) > .1:
                    continue
                readings[index].append(dict(simTime=row['simTime'], speedKph=row['speedKph'],
                    frontReferenceDistanceM=float(distance),
                    wheelLoadG=sum(loads)/(mass*9.80665),
                    slipDeg=abs(row.get('bodySlipAngleDeg') or 0),
                    frontLoadG=sum(w['downForce'] for w in wheels if w.get('name') in ('FL','FR'))/(mass*9.80665),
                    rearLoadG=sum(w['downForce'] for w in wheels if w.get('name') in ('RL','RR'))/(mass*9.80665)))
        for index, rows in readings.items():
            if not rows:
                continue
            cases[index]['observations'].append(dict(file=file.name, samples=len(rows),
                minimumWheelLoadG=min(r['wheelLoadG'] for r in rows),
                minimumFrontLoadG=min(r['frontLoadG'] for r in rows),
                minimumRearLoadG=min(r['rearLoadG'] for r in rows),
                maximumSlipDeg=max(r['slipDeg'] for r in rows),
                speedRangeKph=[min(r['speedKph'] for r in rows),max(r['speedKph'] for r in rows)],
                lowestLoadSample=min(rows,key=lambda r:r['wheelLoadG'])))
    return dict(status='Evidence only; achieved slower passages do not validate the modeled higher-speed load.',
                matchingReference='frontPosXYZ against archived front-reference preferred spline',
                currentProfileSha256=hashlib.sha256(profile_path.read_bytes()).hexdigest(),
                archivedSpeedCandidateSha256=hashlib.sha256((root/'reports/surface_model/speed_candidate.json').read_bytes()).hexdigest(),
                historicalCalibrationFloorG=threshold, cases=list(cases.values()))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('files', nargs='+', type=Path)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    result = audit(args.files)
    args.output.write_text(json.dumps(result, indent=2), encoding='utf-8')
    print(json.dumps(result, indent=2))
