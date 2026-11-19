"""Inspect steering/brake/throttle and plan diagnostics around a slip incident."""
import json
import sys
from pathlib import Path

run = sys.argv[1] if len(sys.argv) > 1 else '20261110T191304Z_328749'
veh = sys.argv[2] if len(sys.argv) > 2 else '38531'
lo = float(sys.argv[3]) if len(sys.argv) > 3 else 9.0
hi = float(sys.argv[4]) if len(sys.argv) > 4 else 17.5
path = Path.home() / f'AppData/Local/BeamNG/BeamNG.drive/current/gt3_fulltelemetry_{run}_veh_{veh}.jsonl'
rows = []
for line in path.open():
    r = json.loads(line)
    if r.get('type') == 'sample' and lo <= r.get('simTime', -1) <= hi:
        rows.append(r)
keys = ['simTime', 'nearestNodeId', 'speedKph', 'bodySlipAngleDeg', 'surfacePlannerMode',
        'steering', 'throttle', 'brake', 'rawBrake', 'requestedBrake',
        'envelopeBrakeFeedforward', 'envelopeDesiredAccel', 'targetSpeed', 'routeSpeed',
        'signedCurvatureDemand', 'lateralG', 'longitudinalG', 'yawRate', 'spinRescueActive',
        'nativeLineOffsetM', 'nativeLineHeadingErrorRad', 'speedMode', 'speedControlActive',
        'surfaceConnectionOffset', 'surfaceConnectionLength', 'surfaceLineJoinFraction',
        'nativePlanCount', 'surfaceCenterReserveM', 'nativeTargetSpeedBeforeHelpers']
for r in rows:
    out = {}
    for k in keys:
        v = r.get(k)
        if isinstance(v, float):
            v = round(v, 3)
        if v is not None:
            out[k] = v
    extra = [k for k in r if 'nit' in k and k not in out]
    print(out, extra if False else '')
