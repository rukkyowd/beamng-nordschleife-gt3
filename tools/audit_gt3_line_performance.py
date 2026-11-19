"""Challenge the candidate at fractional map positions using settled evidence.

Reports contradictions and line differences; never turns an achieved demand
into a proven tire maximum or copies the set-speed controller's pedal commands.
"""
import hashlib
import json
import re
from pathlib import Path
import numpy as np
from scipy.interpolate import CubicSpline
from gt3_speed_envelope import tire_budget,G

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'reports/surface_model'


def audit():
    line_path=OUT/'line_candidate.json';cap_path=OUT/'capability.json'
    line=json.loads(line_path.read_text());cap=json.loads(cap_path.read_text())
    speed=json.loads((OUT/'speed_candidate.json').read_text())
    assert speed['lineSha256']==hashlib.sha256(line_path.read_bytes()).hexdigest()
    evidence=[json.loads(l) for l in (OUT/'capability_evidence.jsonl').open()]
    rows=line['stations'];axis=np.array([r['stationM'] for r in rows]);length=line['lengthM']
    positions=np.array([r['posXYZ'] for r in rows]);normals=np.array([r['normalXYZ'] for r in rows])
    spline=CubicSpline(np.r_[axis,length],np.vstack((positions,positions[0])),axis=0,bc_type='periodic')
    force_bins=[b for b in cap['forceBins'] if b['samples']>=30 and b['runs']>=2]
    mu_x=np.array([(b['minSpeedMps']+b['maxSpeedMps'])/2 for b in force_bins])
    mu_y=np.array([b['rawFrictionEstimateP10']*.95 for b in force_bins])
    sector_source=(ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua').read_text()
    sectors=[(int(a),int(b),name) for a,b,name in re.findall(r'from\s*=\s*(\d+),\s*to\s*=\s*(\d+),\s*name\s*=\s*"([^"]+)"',sector_source)]
    samples=[]
    target_values=np.array([r['targetSpeedKph'] for r in speed['stations']])
    for e in evidence:
        s=e['stationM'];i=int(np.searchsorted(axis,s,side='right')-1)%len(rows);j=(i+1)%len(rows)
        t=((s-axis[i])%length)/((axis[j]-axis[i])%length)
        normal=normals[i]*(1-t)+normals[j]*t;normal/=np.linalg.norm(normal)
        d1=spline(s,1);direction=d1/np.linalg.norm(d1);d2=spline(s,2)
        curvature=(d2-direction*np.dot(direction,d2))/np.dot(d1,d1)
        left=np.cross(normal,direction);left/=np.linalg.norm(left)
        k_l=float(np.dot(curvature,left));k_n=float(np.dot(curvature,normal))
        station=dict(lateralCurvature=k_l,normalCurvature=k_n,normalXYZ=normal,leftXYZ=left)
        v=e['speedMps'];mu=float(np.interp(v,mu_x,mu_y))
        load,lateral,_=tire_budget(v,station,mu,cap['aeroDownforceModel']['conservativeCoefficient'])
        target=np.interp(s,np.r_[axis,length],np.r_[target_values,target_values[0]])
        gap=v*3.6-target
        recorded_k=abs(e['trajectoryLateralCurvature']);similar=abs(abs(k_l)-recorded_k)<=max(.0005,recorded_k*.2)
        same_line=np.linalg.norm((np.array(e['positionXYZ'])-spline(s))[:2])<=1.0
        if gap<=5:classification='no_faster_passage_challenge'
        elif abs(k_l)>recorded_k*1.25+.0005:classification='candidate_line_tighter_than_recorded_path'
        elif similar and e['requiredMu']>mu*1.05:classification='force_estimate_below_achieved_demand'
        elif not same_line:classification='different_line_requires_geometry_comparison'
        else:classification='acceleration_braking_or_model_domain'
        sector=next((name for a,b,name in sectors if e['node'] is not None and a<=e['node']<=b),'unmapped')
        samples.append(dict(run=e['run'],time=e['time'],node=e['node'],sector=sector,stationM=s,
            recordedSpeedKph=v*3.6,candidateSpeedKph=float(target),speedAdvantageKph=float(gap),
            candidateLateralCurvature=k_l,recordedLateralCurvature=e['trajectoryLateralCurvature'],
            candidateNormalCurvature=k_n,recordedNormalCurvature=e['trajectoryNormalCurvature'],
            candidateRequiredMu=abs(lateral)/load if load>0 else None,achievedRequiredMu=e['requiredMu'],modelMu=mu,
            modelNormalLoadG=load/G,measuredNormalLoadG=e['normalLoadAccelMps2']/G,
            candidateLocalCeilingKph=speed['stations'][i]['localCeilingKph'],
            bindingCeilingStationM=speed['stations'][i]['bindingCeilingStationM'],
            bindingDirection=speed['stations'][i]['bindingDirection'],
            recordedPositionXYZ=e['positionXYZ'],candidatePositionXYZ=spline(s).tolist(),
            speedMode=e['mode'],sameLineWithin1M=bool(same_line),classification=classification))
    bins={}
    for r in samples:
        if r['speedAdvantageKph']<=5:continue
        key=(int(r['stationM']//50),r['classification']);bins.setdefault(key,[]).append(r)
    challenges=[]
    for (segment,kind),group in bins.items():
        runs=sorted({r['run'] for r in group})
        challenges.append(dict(fromStationM=segment*50,toStationM=(segment+1)*50,classification=kind,
            runs=runs,samples=len(group),repeatedAcrossRuns=len(runs)>=2,
            medianAdvantageKph=float(np.median([r['speedAdvantageKph'] for r in group])),
            strongest=max(group,key=lambda r:r['speedAdvantageKph'])))
    challenges.sort(key=lambda r:(r['repeatedAcrossRuns'],r['medianAdvantageKph']),reverse=True)
    counts={kind:sum(r['classification']==kind for r in samples) for kind in sorted({r['classification'] for r in samples})}
    result=dict(lineSha256=hashlib.sha256(line_path.read_bytes()).hexdigest(),
        capabilitySha256=hashlib.sha256(cap_path.read_bytes()).hexdigest(),samples=len(samples),classifications=counts,
        challenges=challenges,observations=samples,
        limitations=['Historical Kagoni tire authority was not logged; these runs are not condition-matched to the current no-Kagoni setup.',
                     'Legacy wheel reads could perturb controller inputs; achieved speeds remain observations, while wheel-load-derived force estimates are provisional.',
                     'Local incident exclusion does not establish cumulative damage-free vehicle condition.',
                     '50 m repeated clusters identify investigations, not automatic speed overrides or validated flat-out rules.',
                     'Recorded force demand is demonstrated capability in that passage, not a measured maximum tire coefficient.'])
    (OUT/'performance_challenges.json').write_text(json.dumps(result,separators=(',',':')))
    print(json.dumps(dict(samples=len(samples),classifications=counts,repeatedClusters=sum(r['repeatedAcrossRuns'] for r in challenges)),indent=2))

if __name__=='__main__':audit()
