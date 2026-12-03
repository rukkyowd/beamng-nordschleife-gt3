"""Fit load-vs-speed and achieved force evidence on the measured map surface.

Downforce/mass = wheel normal force/mass - (world acceleration - gravity).normal.
This separates aero load from crests, compressions, grade and banking. It does
not equate achieved lateral demand to a measured maximum tire coefficient.
"""
import argparse
import collections
import json
from pathlib import Path
import numpy as np
from scipy.optimize import least_squares
from scipy.spatial import cKDTree
from investigate_gt3_low_targets import REFERENCES,CONTROLS
from gt3_surface_model import surface_directory
from gt3_line_geometry import load_barrier_survey,barrier_interval,project_samples

ROOT=Path(__file__).resolve().parents[1]
USER=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current'

def aero_model(evidence):
    x=np.array([r['speedMps']**2 for r in evidence])
    y=np.array([r['aeroDownAccelMps2'] for r in evidence])
    assert len(x)>100,'Insufficient settled load evidence'
    # Force the aerodynamic term to zero at zero speed.
    fitted=least_squares(lambda a:a[0]*x-y,[.002],bounds=(0,.02),loss='soft_l1',f_scale=.8)
    coefficient=float(fitted.x[0])
    per_run={}
    groups=collections.defaultdict(list)
    for i,row in enumerate(evidence):
        groups[row['run']].append(i)
    for run,indices in groups.items():
        if len(indices)<=30:continue
        xx,yy=x[indices],y[indices]
        f=least_squares(lambda a:a[0]*xx-yy,[coefficient],bounds=(0,.02),loss='soft_l1',f_scale=.8)
        per_run[run]=dict(samples=len(indices),coefficient=float(f.x[0]),
            residualP90Mps2=float(np.quantile(abs(f.x[0]*xx-yy),.9)))
    return dict(formula='downforce/mass = coefficient * speedMps^2',coefficient=coefficient,
        conservativeCoefficient=min(v['coefficient'] for v in per_run.values()),perRun=per_run,
        calibratedSpeedRangeMps=[float(np.sqrt(x.min())),float(np.sqrt(x.max()))],
        residualMedianMps2=float(np.median(abs(coefficient*x-y))),
        source='sum wheel downForce minus gravity-corrected world acceleration projected on map collision normal')


def force_bins(evidence):
    bins=[]
    for low in range(10,80,5):
        subset=[r for r in evidence if low<=r['speedMps']<low+5]
        if not subset:continue
        bins.append(dict(minSpeedMps=low,maxSpeedMps=low+5,samples=len(subset),runs=len({r['run'] for r in subset}),
            achievedLateralAccelP90=float(np.quantile([r['achievedLateralAccelMps2'] for r in subset],.9)),
            requiredMuP90=float(np.quantile([r['requiredMu'] for r in subset],.9)),
            rawFrictionEstimateP10=float(np.quantile([r['rawFrictionEstimate'] for r in subset],.1))))
    return bins


def fit(output=ROOT/'reports/surface_model/capability.json'):
    corridor=json.loads((ROOT/'reports/surface_model/corridor.json').read_text())
    dimensions=json.loads((surface_directory()/'vehicle_dimensions.json').read_text())
    mass=dimensions['nodeMassKg']
    positions=np.array([r['navigationPosXYZ'] for r in corridor['stations']]);tree=cKDTree(positions)
    axis=np.array([r['stationM'] for r in corridor['stations']])
    normals=np.array([r['surfaceHit']['normal'] for r in corridor['stations']])
    tangents=np.array([r['tangentXYZ'] for r in corridor['stations']])
    _,surveys=load_barrier_survey();road_bounds=[]
    for row in corridor['stations']:
        left=np.array([-row['tangentXYZ'][1],row['tangentXYZ'][0],0.]);left/=np.linalg.norm(left)
        a,b=row['roadInterval']['low'],row['roadInterval']['high']
        if b-a>1.6*(row['navigationLeftM']-row['navigationRightM']):
            a=max(a,row['navigationRightM']);b=min(b,row['navigationLeftM'])
        road_bounds.append(barrier_interval(row['navigationPosXYZ'],left,surveys[round(row['stationM'],3)],a,b)[:2])
    road_bounds=np.array(road_bounds)
    all_evidence=[];sources=[];pedal_bins=collections.defaultdict(lambda:collections.defaultdict(list))
    pedal_runs=collections.defaultdict(lambda:collections.defaultdict(lambda:collections.defaultdict(list)))
    pedal_speeds=collections.defaultdict(lambda:collections.defaultdict(list))
    for run,vehicle,cutoff in REFERENCES+CONTROLS:
        path=USER/f'gt3_fulltelemetry_{run}_veh_{vehicle}.jsonl'
        lean=[];stream_meta={}
        for line in path.open():
            try:r=json.loads(line)
            except ValueError:continue
            if r.get('type')=='meta':stream_meta=r
            if r.get('type')!='sample':continue
            if r['simTime']>cutoff:break
            wheels=r.get('wheels') or []
            if len(wheels)!=4:continue
            lean.append(dict(time=r['simTime'],position=r['posXYZ'],velocity=r['velXYZ'],speed=r['speedMps'],
                slip=r.get('bodySlipAngleDeg') or 0,load=sum(w.get('downForce') or 0 for w in wheels),
                minWheelLoad=min(w.get('downForce') or 0 for w in wheels),
                throttle=r.get('throttle') or 0,brake=r.get('brake') or 0,gear=r.get('gear'),
                friction=r.get('staticFrictionCoef'),mode=r.get('speedMode'),node=r.get('nearestNodeId')))
        sources.append(dict(run=run,path=str(path),cutoff=cutoff,samples=len(lean),
            streamSchemaVersion=stream_meta.get('schemaVersion'),wheelReadMode=stream_meta.get('wheelReadMode','unverified_legacy_reader')))
        print(f'Matching {run}: {len(lean)} samples',flush=True)
        if len(lean)<20:continue
        times=np.array([r['time'] for r in lean]);vel=np.array([r['velocity'] for r in lean])
        indices,fractions,projected,distance,matched_station=project_samples(
            [r['position'] for r in lean],positions,axis,corridor['lengthM'])
        slip=np.array([r['slip'] for r in lean]);incident=np.flatnonzero(abs(slip)>8)
        for i in range(6,len(lean)-6,3):
            r=lean[i];elapsed=times[i+5]-times[i-5]
            if not .3<elapsed<.6 or r['speed']<10 or r['minWheelLoad']<300 or abs(r['slip'])>2.5:continue
            if len(incident) and np.min(abs(times[incident]-r['time']))<=5:continue
            if abs(slip[i+5]-slip[i-5])/elapsed>2:continue
            index=indices[i];following=(index+1)%len(positions);fraction=fractions[i]
            normal=normals[index]*(1-fraction)+normals[following]*fraction;normal/=np.linalg.norm(normal)
            tangent=tangents[index]*(1-fraction)+tangents[following]*fraction;tangent/=np.linalg.norm(tangent)
            left=np.cross(normal,tangent);left/=np.linalg.norm(left)
            horizontal_left=np.array([-tangent[1],tangent[0],0.]);horizontal_left/=np.linalg.norm(horizontal_left)
            offset=np.dot(np.array(r['position'])-projected[i],horizontal_left)
            bounds=road_bounds[index]*(1-fraction)+road_bounds[following]*fraction
            if offset<bounds[0]+dimensions['widthM']/2+.25 or offset>bounds[1]-dimensions['widthM']/2-.25:continue
            if distance[i]>15 or abs(r['position'][2]-projected[i,2])>2:continue
            acc=(vel[i+5]-vel[i-5])/elapsed
            contact=acc-np.array([0,0,-9.80665])
            aero=r['load']/mass-np.dot(contact,normal)
            lateral=float(np.dot(contact,left));longitudinal=float(np.dot(contact,tangent))
            if not (-2<aero<35) or r['friction'] is None:continue
            evidence=dict(run=run,time=r['time'],node=r['node'],stationM=float(matched_station[i]),speedMps=r['speed'],
                positionXYZ=r['position'],roadOffsetM=float(offset),roadNormalXYZ=normal.tolist(),roadLeftXYZ=left.tolist(),
                bodySlipDeg=r['slip'],gear=r['gear'],throttle=r['throttle'],brake=r['brake'],
                kinematicAccelerationXYZ=acc.tolist(),
                trajectoryLateralCurvature=float(np.dot(acc,left)/r['speed']**2),
                trajectoryNormalCurvature=float(np.dot(acc,normal)/r['speed']**2),
                aeroDownAccelMps2=float(aero),normalLoadAccelMps2=r['load']/mass,
                achievedLateralAccelMps2=abs(lateral),requiredMu=abs(lateral)/(r['load']/mass),
                rawFrictionEstimate=r['friction'],mode=r['mode'])
            all_evidence.append(evidence)
            key=(r['gear'],int(r['speed']//5)*5)
            def observe(channel,value):
                pedal_bins[key][channel].append(value);pedal_runs[key][channel][run].append(value)
                pedal_speeds[key][channel].append(r['speed'])
            if r['throttle']>.95 and r['brake']<.01:observe('drive',longitudinal)
            if r['throttle']>.2 and r['brake']<.01 and longitudinal>0:observe('driveAchieved',longitudinal)
            if r['throttle']<.01 and r['brake']>.8:observe('brake',-longitudinal)
            if r['throttle']<.01 and r['brake']<.01:observe('coast',-longitudinal)
            settled_straight=abs(lateral)<.2*9.80665 and abs(r['slip'])<1 and abs(np.dot(acc,normal))<2
            same_gear=all(p['gear']==r['gear'] for p in lean[i-5:i+6])
            if settled_straight and same_gear and r['throttle']>.95 and r['brake']<.01 and longitudinal>0:
                observe('straightDrive',longitudinal)
            if settled_straight and i>=13 and i+13<len(lean) and r['gear'] and r['gear']>0:
                window=lean[i-13:i+14]
                sustained=window[-1]['time']-window[0]['time']>=1
                if sustained and all(p['gear']==r['gear'] and p['throttle']<.01 and p['brake']<.01 for p in window) and longitudinal<0:
                    observe('sustainedStraightCoast',-longitudinal)
    bins=[]
    for key,channels in sorted(pedal_bins.items(),key=lambda kv:(kv[0][0] or 0,kv[0][1])):
        bins.append(dict(gear=key[0],minSpeedMps=key[1],maxSpeedMps=key[1]+5,
            observations={channel:dict(samples=len(values),runs=len(pedal_runs[key][channel]),
                         perRunP75={name:float(np.quantile(v,.75)) for name,v in pedal_runs[key][channel].items()},
                         perRunP10={name:float(np.quantile(v,.1)) for name,v in pedal_runs[key][channel].items()},
                         observedMinSpeedMps=float(min(pedal_speeds[key][channel])),observedMaxSpeedMps=float(max(pedal_speeds[key][channel])),
                         p10=float(np.quantile(values,.1)),
                         p50=float(np.quantile(values,.5)),p90=float(np.quantile(values,.9)))
                          for channel,values in channels.items()}))
    coast_evidence=[]
    for b in bins:
        c=b['observations'].get('sustainedStraightCoast')
        if c and c['samples']>=10 and c['runs']>=2:
            coast_evidence.append(dict(gear=b['gear'],minSpeedMps=c['observedMinSpeedMps'],maxSpeedMps=c['observedMaxSpeedMps'],
                resistanceMps2=min(c['perRunP10'].values()),samples=c['samples'],runs=c['runs'],
                status='screened historical evidence; runtime unvalidated'))
    probe_path=ROOT/'reports/surface_model/coast_probe_calibration.json'
    if probe_path.exists():
        probes=json.loads(probe_path.read_text())
        if probes.get('conditions',{}).get('kagoniAbsent') is True:
            for entry in probes['entries']:
                coast_evidence.append(dict(entry,status='controlled current no-Kagoni probe; runtime unvalidated'))
    result=dict(schemaVersion=1,vehicle=dimensions,sources=sources,settledSamples=len(all_evidence),
        dataQuality=dict(historicalWheelLoadsProvisional=any(s['wheelReadMode']!='published_gfx_snapshot' for s in sources),
            wheelReadAudit='sources/wheel_getter_read_audit.json',
            reason='Legacy logger called a destructive wheel accumulator getter; wheel-load fits and unperturbed controller behavior require fresh verification.'),
        aeroDownforceModel=aero_model(all_evidence),
        forceBins=force_bins(all_evidence),pedalBins=bins,coastEvidenceBins=coast_evidence,
        limitations=['Fitted aerodynamic residual assumes wheel downForce is total tire normal load and aero follows local road normal.',
            'Historical wheel accumulator reads could perturb the native wheel-state inputs; the load fit is provisional, not an accepted runtime calibration.',
            'Collision normals are matched to nearby 5m road stations; detailed road undulations can remain in the residual.',
            'Local stability and incident exclusion do not certify cumulative damage; run-to-run agreement is required.',
            'Raw friction is an engine estimate; observed lateral forces are achieved demand, not independently measured tire maxima.',
            'Pedal bins are achieved net force per mass; coast bins are not validated unless sustained and gear-consistent.'])
    output=Path(output);output.write_text(json.dumps(result,indent=2))
    (output.parent/'capability_evidence.jsonl').write_text(''.join(json.dumps(r)+'\n' for r in all_evidence))
    print(json.dumps({k:result[k] for k in ('settledSamples','aeroDownforceModel')},indent=2))

def refit_archived(archive,output):
    with (archive/'capability_evidence.jsonl').open(encoding='utf-8') as source:
        evidence=[json.loads(row) for row in source]
    original=json.loads((archive/'capability.json').read_text(encoding='utf-8'))
    # Gear-window classifications were made from the full original streams.
    # Keep those measured bins when only the screened observations survive.
    result=dict(original,settledSamples=len(evidence),
        aeroDownforceModel=aero_model(evidence),forceBins=force_bins(evidence),
        refitEvidence='archived screened samples; original drive and coast bins')
    output.write_text(json.dumps(result,indent=2),encoding='utf-8')
    print(json.dumps({'settledSamples':len(evidence),
        'aeroCoefficient':result['aeroDownforceModel']['conservativeCoefficient'],
        'forceBins':len(result['forceBins'])},indent=2))


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=Path,default=ROOT/'reports/surface_model/capability.json')
    parser.add_argument('--archived-evidence',type=Path)
    args=parser.parse_args()
    if args.archived_evidence:
        refit_archived(args.archived_evidence,args.output)
    else:
        fit(args.output)
