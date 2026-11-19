"""Fit observed effective steering/yaw response from settled clean passages.
This is a bicycle-model response, not measured rack lock; no runtime activation.
"""
import json,math
from pathlib import Path
from collections import defaultdict
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
USER=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current'
RUNS=['20261110T161204Z_270958','20261110T161326Z_352596','20261110T161751Z_618042']
WHEELBASE=2.659701146

def fit():
    bins=defaultdict(lambda:defaultdict(list));sources=[]
    for run in RUNS:
        for path in USER.glob(f'gt3_fulltelemetry_{run}_veh_*.jsonl'):
            records=[json.loads(l) for l in path.open()];meta=records[0]
            if meta.get('schemaVersion')!=2:continue
            rows=[r for r in records if r.get('type')=='sample'];accepted=0
            for i in range(6,len(rows)-6):
                r=rows[i];v=r.get('longitudinalVel') or 0;u=r.get('steering') or 0;yaw=r.get('yawRate') or 0
                if v<15 or abs(u)<.02 or abs(yaw)<.05:continue
                window=rows[i-5:i+6]
                if any(abs(w.get('bodySlipAngleDeg') or 0)>2 or w.get('brake',1)>.03 or w.get('brokenAeroAttachments') or w.get('kagoniThermalExtensionLoaded') is not False for w in window):continue
                if max(w['steering'] for w in window)-min(w['steering'] for w in window)>.035:continue
                if max(w['yawRate'] for w in window)-min(w['yawRate'] for w in window)>.05:continue
                if len({w.get('gear') for w in window})!=1:continue
                wheels=r.get('wheels',[])
                if len(wheels)!=4 or any((w.get('downForce') or 0)<300 or w.get('material1')!=10 or w.get('material2')!=4 for w in wheels):continue
                curvature=yaw/v
                gain=math.atan(WHEELBASE*curvature)/u
                if not .02<abs(gain)<2:continue
                bins[(int(v//5)*5,1 if u>0 else -1)][run].append((gain,v))
                accepted+=1
            sources.append(dict(file=str(path),run=run,acceptedSamples=accepted))
    output=[]
    for (low,side),runs in sorted(bins.items()):
        runs={k:v for k,v in runs.items() if len(v)>=5}
        if len(runs)<2:continue
        lo=max(min(v for _,v in rr) for rr in runs.values());hi=min(max(v for _,v in rr) for rr in runs.values())
        if lo>=hi:continue
        gain=[a for rr in runs.values() for a,_ in rr]
        output.append(dict(minSpeedMps=lo,maxSpeedMps=hi,inputSign=side,effectiveGainMedian=float(np.median(gain)),effectiveGainP10=float(np.quantile(gain,.1)),effectiveGainP90=float(np.quantile(gain,.9)),samples=len(gain),runs=list(runs)))
    report=dict(kind='observed_bicycle_steering_response',wheelbaseM=WHEELBASE,bins=output,sources=sources,runtimeEnabled=False,limitations=['Yaw/longitudinal velocity imply effective bicycle steering, not actual wheel angle.','Only settled, unchanged-gear, low-slip, zero-brake asphalt samples from clean opening validations are included.','Sparse matched speed/direction domains only; no extrapolation or steering-controller replacement.'])
    (ROOT/'reports/surface_model/steering_response.json').write_text(json.dumps(report,indent=2))
    print(json.dumps(dict(accepted=sum(s['acceptedSamples'] for s in sources),bins=output),indent=2))
if __name__=='__main__':fit()
