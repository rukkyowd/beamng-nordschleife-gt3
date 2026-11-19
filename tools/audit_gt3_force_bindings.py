"""Attribute added guard braking to raw crest caps or surface force constraints."""
import argparse
import json
from collections import Counter
from pathlib import Path
from lupa.luajit21 import LuaRuntime

ROOT=Path(__file__).resolve().parents[1]
PROFILE=ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json'


def audit(path,seconds):
    profile=json.loads(PROFILE.read_text())
    lua=LuaRuntime(unpack_returned_tuples=True)
    surface=lua.execute((ROOT/'lua/common/gt3/nativeSurface650.lua').read_text())
    context=dict(mapVerified=True,level=profile['level'],sourceHash=profile['sourceHashes']['line_candidate.json'],
                 widthM=profile['vehicle']['widthM'],lengthM=profile['vehicle']['lengthM'])
    assert surface.configure(lua.table_from(profile,recursive=True),'scintilla','sro_gt3_sequential',lua.table_from(context))
    counts=Counter();examples={};floor=profile['minimumNormalLoadG']
    with path.open(encoding='utf-8') as stream:
        for line in stream:
            try:row=json.loads(line)
            except json.JSONDecodeError:break
            if row.get('type')!='sample':continue
            if row['simTime']>seconds:break
            decision=row.get('pedalDecision') or {}
            if decision.get('action')!='brake' or decision.get('nativeBrake',0)>.01:continue
            dt=row.get('dtSim',.04)
            point=next((p for p in row.get('nativePlanPoints',[]) if p.get('pathIndex')==decision.get('limitingPathIndex')),None)
            ceiling=decision.get('ceilingMps')
            kind='unattributed';normal=None
            if point and ceiling is not None:
                raw=point.get('crestKinkSpeedCeiling')
                if raw is not None and abs(raw-ceiling)<.03:kind='raw_crest_or_kink_cap'
                elif abs((point.get('horizontalSpeedCeiling') or 1e6)-ceiling)<.03:
                    center=point.get('roadCenterXYZ')
                    curvature=point.get('surfaceNormalCurvature')
                    surface.selectLineRepair(lua.table_from(dict(gt3RaceEnabled=True,gt3SurfaceLineEnabled=True,
                        gt3OpeningLineRepairEnabled=row.get('openingLineRepairActive') is True)))
                    sample=surface.project(lua.table_from(center)) if center else None
                    if sample and curvature is not None:
                        normal=(ceiling**2*curvature+9.80665*sample.up[3]
                                +profile['downforceCoefficient']*min(ceiling**2,profile['calibratedMaxSpeedMps']**2))/9.80665
                        kind='surface_minimum_normal_load' if abs(normal-floor)<.03 else 'surface_lateral_force'
            counts[kind]+=dt
            examples.setdefault(kind,dict(simTime=row['simTime'],node=row.get('nearestNodeId'),
                limitingNode=decision.get('limitingPathIndex'),distanceM=decision.get('limitingDistanceM'),
                speedKph=row['speedKph'],ceilingKph=ceiling*3.6 if ceiling is not None else None,
                normalLoadGAtCeiling=normal,minimumModelNormalLoadG=floor))
    return dict(capture=str(path),seconds=seconds,addedBrakeSeconds=dict(counts),examples=examples,
                limitation='Constraint attribution only; neither an unnecessary-braking verdict nor validation of predicted load.')


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('capture',type=Path)
    p.add_argument('--seconds',type=float,default=150);p.add_argument('--output',type=Path,required=True)
    a=p.parse_args();result=audit(a.capture,a.seconds)
    a.output.write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2))
