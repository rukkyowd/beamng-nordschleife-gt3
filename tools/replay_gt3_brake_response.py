"""Replay response learning for coverage only; this does not predict achieved pace."""
import argparse
import json
from pathlib import Path
from lupa.luajit21 import LuaRuntime


def replay(path):
    root = Path(__file__).resolve().parents[1]
    lua = LuaRuntime(unpack_returned_tuples=True)
    response = lua.execute((root/'lua/common/gt3/nativeBrakeResponse.lua').read_text())
    previous_time = None
    observed = []
    changed = []
    with path.open(encoding='utf-8') as stream:
        for line in stream:
            row = json.loads(line)
            if row.get('type') != 'sample':
                continue
            time = row['simTime']
            dt = time-previous_time if previous_time is not None else .04
            previous_time = time
            decision = next((v for v in row.values() if isinstance(v, dict) and 'nativeBrake' in v), {})
            speed = row['speedMps']
            resistance = decision.get('resistanceMps2') or min(3.5, max(.6, .5+.0006*speed**2))
            grip = row['staticFrictionCoef']
            count_before = len(response.samples)
            loaded=sum(1 for wheel in row.get('wheels',[]) if (wheel.get('downForce') or 0)>100)
            if row.get('wheelDataAgeSim',999)>.1:
                loaded=0
            response.observe(lua.table_from(dict(time=time, dt=dt, speed=speed,
                grade=-9.80665*row['dirVecXYZ'][2], resistance=resistance,
                brake=row.get('brake', 0), throttle=row.get('throttle', 0),
                parkingBrake=row.get('parkingbrake', 0), gear=row['gear'],
                slip=row.get('bodySlipAngleDeg') or 0, lateralG=row.get('lateralG'), grip=grip,
                loadedWheels=loaded)))
            if response.age == 0 and len(response.samples) >= count_before:
                observed.append(response.samples[len(response.samples)].gain)
            required = decision.get('requiredDecelMps2')
            if decision.get('action') != 'brake' or decision.get('nativeBrake') != 0 or required is None:
                continue
            budget = max(.3, grip)*9.80665*.65
            correction = response.pedal(required, budget, speed, grip)
            if correction is not None:
                pedal, gain = correction
                original = max(.08, min(1, required/budget))
                if pedal < original-.01:
                    changed.append(dict(simTime=time, node=row.get('nearestNodeId'),
                        requiredDecelMps2=required, originalPedal=original,
                        candidatePedal=pedal, measuredResponseGain=gain, dt=dt))
    gains = sorted(observed)
    return dict(status='Replay coverage only; no achieved pace or stability claim.', file=path.name,
                learningSamples=len(gains),
                measuredGainP10=gains[int(len(gains)*.1)] if gains else None,
                measuredGainMedian=gains[len(gains)//2] if gains else None,
                changedFrames=len(changed), changedSeconds=sum(r['dt'] for r in changed),
                corrections=changed)


if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('file',type=Path)
    parser.add_argument('--output',required=True,type=Path)
    args=parser.parse_args()
    result=replay(args.file)
    args.output.write_text(json.dumps(result,indent=2),encoding='utf-8')
    print(json.dumps({k:v for k,v in result.items() if k!='corrections'},indent=2))
