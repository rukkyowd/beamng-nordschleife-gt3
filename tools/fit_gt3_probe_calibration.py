"""Condition-matched, non-destructive coast and direct-aero probe evidence."""
from collections import defaultdict
import hashlib
import json
from pathlib import Path
import numpy as np
from gt3_line_geometry import project_samples

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'reports/surface_model'
USER=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current'
G=9.80665


def coast_energy_resistance(before,after,distance):
    if distance<=0:raise ValueError('Positive traveled distance required')
    return ((before['speedMps']**2-after['speedMps']**2)*.5
            -G*(after['cgPosXYZ'][2]-before['cgPosXYZ'][2]))/distance


def fit_direct_aero_model(bins,sources):
    """One continuous quadratic load model, gated by repeated speed coverage."""
    if len(sources)<6 or len({s['requestedKph'] for s in sources})<3 or not bins:
        return None
    if any(len(b['runs'])<2 for b in bins): return None
    low=min(b['minSpeedMps'] for b in bins);high=max(b['maxSpeedMps'] for b in bins)
    if high-low<35: return None
    coefficients=[b['coefficientMedian'] for b in bins]
    spread=max(coefficients)/min(coefficients)-1
    if spread>.05: return None
    return dict(kind='direct_force_quadratic',coefficient=min(b['coefficientP10'] for b in bins),
        observedSpeedRangeMps=[low,high],calibratedMaxSpeedMps=high,
        binMedianRelativeSpread=spread,sources=[s['run'] for s in sources],
        assumptions=['Zero aero force at zero speed; quadratic interpolation between measured speed bands.',
                     'Below the lowest measured speed the quadratic law is a physical model assumption.',
                     'Aero force held constant above the highest calibrated speed.'],runtimeValidated=False)


def fit():
    corridor=json.loads((OUT/'corridor.json').read_text())
    dims=json.loads((OUT/'sources/vehicle_dimensions.json').read_text());mass=dims['nodeMassKg']
    centers=np.array([r['navigationPosXYZ'] for r in corridor['stations']])
    axis=np.array([r['stationM'] for r in corridor['stations']])
    up=np.array([r['surfaceHit']['normal'] for r in corridor['stations']])
    coast_bins=defaultdict(lambda:defaultdict(list));aero_bins=defaultdict(lambda:defaultdict(list))
    sources=[];evidence=[]
    for path in sorted(USER.glob('gt3_fulltelemetry_coast_*_veh_*.jsonl')):
        records=[json.loads(l) for l in path.open()];meta=records[0]
        if meta.get('schemaVersion')!=2 or meta.get('wheelReadMode')!='published_gfx_snapshot':continue
        config=meta.get('config',{})
        if config.get('vehicleConfig')!='sro_gt3_sequential':continue
        rows=[r for r in records if r.get('type')=='sample']
        if not rows or records[-1].get('reason')!='coast_probe_finished':continue
        if any(r.get('kagoniThermalExtensionLoaded') is not False for r in rows):continue
        if max(r.get('engineDamageSum') or 0 for r in rows)>1000:continue
        if not any(r.get('event')=='aeroGetterRepeatability' and r.get('repeatable') for r in records):continue
        source=dict(file=str(path),run=meta['runId'],sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
                    requestedKph=config.get('requestedKph'),samples=len(rows),coastAcceptedSamples=0,aeroAcceptedSamples=0)
        points=np.array([r['cgPosXYZ'] for r in rows])
        index,fraction,_,_,stations=project_samples(points,centers,axis,corridor['lengthM'])
        normals=up[index]*(1-fraction[:,None])+up[(index+1)%len(up)]*fraction[:,None]
        normals/=np.linalg.norm(normals,axis=1)[:,None]
        for i in range(6,len(rows)-6):
            r=rows[i];v=r['speedMps']
            if v<15 or abs(r.get('bodySlipAngleDeg') or 0)>1 or abs(r.get('lateralG') or 0)>.2:continue
            if (r.get('wheelDataAgeSim') or 0)>.1 or len(r.get('wheels',[]))!=4:continue
            if min(w.get('downForce') or 0 for w in r['wheels'])<300:continue
            if r.get('aeroForceXYZ') is None:continue
            force=np.array(r['aeroForceXYZ']);normal=normals[i]
            coefficient=-float(force@normal)/mass/v**2
            if r.get('probePhase')=='coast' and 0<coefficient<.01:
                aero_bins[int(v//5)*5][meta['runId']].append((coefficient,v))
                source['aeroAcceptedSamples']+=1
            window=rows[i-5:i+6]
            if not all(w.get('probePhase')=='coast' and w.get('gear')==r.get('gear') and
                       w.get('throttle',1)<.01 and w.get('brake',1)<.01 for w in window):continue
            distance=float(np.linalg.norm(np.diff(points[i-5:i+6],axis=0),axis=1).sum())
            resistance=coast_energy_resistance(window[0],window[-1],distance)
            if not 0<resistance<5:continue
            key=(r['gear'],int(v//5)*5)
            coast_bins[key][meta['runId']].append((resistance,v));source['coastAcceptedSamples']+=1
            evidence.append(dict(run=meta['runId'],time=r['simTime'],stationM=float(stations[i]),gear=r['gear'],
                speedMps=v,resistanceMps2=resistance,directDownforceCoefficient=coefficient))
        sources.append(source)
    entries=[]
    for (gear,low),runs in sorted(coast_bins.items()):
        runs={k:v for k,v in runs.items() if len(v)>=5}
        if len(runs)<2:continue
        minimum=max(min(v for _,v in samples) for samples in runs.values())
        maximum=min(max(v for _,v in samples) for samples in runs.values())
        if minimum>=maximum:continue
        values=[x for samples in runs.values() for x,_ in samples]
        entries.append(dict(gear=gear,minSpeedMps=minimum,maxSpeedMps=maximum,
            resistanceMps2=min(float(np.quantile([x for x,_ in samples],.1)) for samples in runs.values()),
            samples=len(values),runs=sorted(runs),medianResistanceMps2=float(np.median(values)),
            source='controlled no-Kagoni free-roll; CG potential-energy correction; no brake/throttle/shift windows'))
    aero=[]
    for low,runs in sorted(aero_bins.items()):
        runs={k:v for k,v in runs.items() if len(v)>=5}
        if len(runs)<2:continue
        minimum=max(min(v for _,v in s) for s in runs.values());maximum=min(max(v for _,v in s) for s in runs.values())
        if minimum>=maximum:continue
        values=[x for samples in runs.values() for x,_ in samples]
        aero.append(dict(minSpeedMps=minimum,maxSpeedMps=maximum,
            coefficientP10=float(np.quantile(values,.1)),coefficientMedian=float(np.median(values)),
            coefficientP90=float(np.quantile(values,.9)),samples=len(values),runs=sorted(runs)))
    result=dict(schemaVersion=1,vehicleModel='scintilla',vehicleConfig='sro_gt3_sequential',
        conditions=dict(kagoniAbsent=True,surface='surveyed Nordschleife asphalt',ambientWind='not independently logged'),
        sources=sources,entries=entries,directAeroBins=aero,directAeroModel=fit_direct_aero_model(aero,sources),runtimeValidated=False,
        limitations=['Only the observed intersection of repeated gear/speed ranges is supported; no extrapolation.',
                     'The resistance includes aerodynamic drag, rolling resistance and engine braking in the observed gear.',
                     'Direct-aero evidence applies to this current configuration/condition; historical tire-mod runs are separate.',
                     'A steady speed envelope and controller tracking still require separate verification.'])
    (OUT/'coast_probe_calibration.json').write_text(json.dumps(result,indent=2))
    (OUT/'coast_probe_evidence.jsonl').write_text(''.join(json.dumps(r)+'\n' for r in evidence))
    print(json.dumps(dict(sources=len(sources),coastBins=len(entries),aeroBins=len(aero),coastSamples=len(evidence))))

if __name__=='__main__':fit()
