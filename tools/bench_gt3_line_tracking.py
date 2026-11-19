"""Damping benchmark, not a BeamNG validation or a steering plant calibration.

Perturb a locally steady path. Sweep speed, yaw-response lag and steering gain;
retain the native position/heading feedback in both runs. This checks that the
additional bounded feedback does not rely on one idealized actuator response.
"""
import json,math
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1];lua=LuaRuntime(unpack_returned_tuples=True)
tracking=lua.execute((root/'lua/common/gt3/nativeLineTracking.lua').read_text())
rows=[]
def simulate(speed,lag,gain_factor,sign,enabled):
    tracking.reset();dt=.02;e=sign;edot=sign*1.5;omega_error=0;peak=0;integral=0
    nominal_omega=.5*9.80665/speed;max_omega=1.5*9.80665/speed
    gain=speed*.55/2.6596438*gain_factor;lookahead=speed*.6+1
    for _ in range(1000):
        correction=0
        if enabled:
            state=lua.table_from(dict(enabled=True,reference=dict(preferred=[0,0,0],lateral=[0,1,0]),position=[0,e,0],velocity=[speed,edot,0],joinFraction=1,clearAir=True,traffic=False,egoAnchored=False,speed=speed,forward=speed,bodySlipDeg=0,recovering=False,lookahead=lookahead),recursive=True)
            correction,_=tracking.update(state,dt)
        native_error=math.atan(e/lookahead)+math.atan(edot/speed)
        target_error=-gain*(native_error+correction)
        omega_error+=(target_error-omega_error)*dt/lag
        omega_error=max(-max_omega,min(max_omega,nominal_omega+omega_error))-nominal_omega
        edot+=speed*omega_error*dt;e+=edot*dt
        peak=max(peak,abs(e));integral+=e*e*dt
    return dict(peakErrorM=peak,rmsErrorM=math.sqrt(integral/20),finalErrorM=e,finalLateralSpeedMps=edot)
for speed in (20,40,60,70):
    for lag in (.05,.1,.2):
        for gain in (.25,.5,1):
            for sign in (-1,1):
                base=simulate(speed,lag,gain,sign,False);candidate=simulate(speed,lag,gain,sign,True)
                assert abs(candidate['finalErrorM'])<.05 and abs(candidate['finalLateralSpeedMps'])<.1
                assert candidate['peakErrorM']<=base['peakErrorM']+.01,(speed,lag,gain,sign,base,candidate)
                rows.append(dict(speedMps=speed,yawLagSeconds=lag,steeringGainFactor=gain,errorSign=sign,baseline=base,candidate=candidate))
out=root/'reports/pace_stability_recovery/line_tracking_damping_bench.json'
ratios=[r['candidate']['rmsErrorM']/r['baseline']['rmsErrorM'] for r in rows]
summary=dict(worstRmsRatio=max(ratios),meanRmsRatio=sum(ratios)/len(ratios),worstPeakErrorChangeM=max(r['candidate']['peakErrorM']-r['baseline']['peakErrorM'] for r in rows))
out.write_text(json.dumps(dict(summary=summary,cases=rows,limitation=__doc__),indent=2)+'\n')
assert summary['worstRmsRatio']<=1.01,'reject material damping/settling regression'
assert summary['meanRmsRatio']<1,'additional damping must improve the aggregate perturbation response'
print(f'PASS {len(rows)} speed/lag/gain/direction perturbations: bounded convergence, aggregate RMS improvement and peak bound; {summary}')
