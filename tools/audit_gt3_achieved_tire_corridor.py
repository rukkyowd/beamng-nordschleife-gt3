"""Audit recorded wheel hub/width projections against the actual Lua road model.

This estimates lateral tire edges at each hub station, not the full contact
patch or collision surface. Junction bounds remain unvalidated; airborne,
stale and missing wheel states are separated from loaded-contact evidence.
"""
import argparse,collections,hashlib,json,math,re
from pathlib import Path
from lupa.luajit21 import LuaRuntime
p=argparse.ArgumentParser(description=__doc__);p.add_argument('capture',type=Path);p.add_argument('--end-sim',type=float,default=math.inf);p.add_argument('--materials-path',type=Path);p.add_argument('--output',type=Path,required=True);a=p.parse_args()
root=Path(__file__).resolve().parents[1]
profile_path=root/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json'
profile=json.loads(profile_path.read_text());lua=LuaRuntime(unpack_returned_tuples=True)
provider_path=root/'lua/common/gt3/nativeSurface650.lua';surface=lua.execute(provider_path.read_text())
tab=lambda v:lua.table_from(v,recursive=True)
assert surface.configure(tab(profile),'scintilla','sro_gt3_sequential',tab(dict(mapVerified=True,level=profile['level'],sourceHash=profile['sourceHashes']['line_candidate.json'],widthM=profile['vehicle']['widthM'],lengthM=profile['vehicle']['lengthM'])))
material_names={}
if a.materials_path:
    section=a.materials_path.read_text().split('"particles":',1)[0]
    names=re.findall(r'^\s*\["([A-Z_]+)"\s*,',section,re.M)
    material_names={i+2:name for i,name in enumerate(names)}
    assert material_names[4]=='RUBBER' and material_names[10]=='ASPHALT' and material_names[20]=='GRASS' and material_names[29]=='RUMBLE_STRIP'
counts=collections.Counter();materials=collections.Counter();loaded_materials=collections.Counter();grass_intervals=[];grass_current=None;intervals=[];current=None;last=None;worst=None
for line in a.capture.open():
    try:r=json.loads(line)
    except json.JSONDecodeError:
        if line.endswith('\n'):raise
        break
    if r.get('type')!='sample':continue
    t=r['simTime']
    if t>a.end_sim:break
    dt=0 if last is None else max(0,min(.1,t-last));last=t;counts['samples']+=1
    stale=r.get('wheelDataAgeSim') is None or r['wheelDataAgeSim']>.1
    found=[];contacts=set();grass=[]
    for w in r.get('wheels',[]):
        if not stale and (w.get('downForce') or 0)>100:
            ground=next((material_names.get(w.get(k)) for k in ('material1','material2') if material_names.get(w.get(k)) not in (None,'RUBBER')),None)
            if ground:contacts.add(ground)
            if ground=='GRASS':grass.append(w.get('name'))
        pos=w.get('hubPosXYZ');width=w.get('tireWidth')
        if not pos or not width:
            counts['missingWheelGeometry']+=1;continue
        s=surface.project(tab(pos))
        if not s:
            counts['unprojectedWheels']+=1;continue
        offset=sum((pos[k]-s.center[k+1])*s.left[k+1] for k in (0,1))
        # Half the tire width is a conservative lateral projection even when
        # the wheel is steered relative to the surveyed section.
        clearance=min(s.roadHigh-offset,offset-s.roadLow)-width*.5
        item=dict(time=t,node=r.get('nearestNodeId'),stationM=s.s,wheel=w.get('name'),clearanceM=clearance,junction=bool(s.junction),downForce=w.get('downForce'),material1=w.get('material1'),material2=w.get('material2'),stale=stale,speedKph=r.get('speedKph'))
        if worst is None or clearance<worst['clearanceM']:worst=item
        counts['projectedWheelSamples']+=1
        if clearance<-.03:
            item['loadedFresh']=not stale and (w.get('downForce') or 0)>100
            found.append(item)
            counts['outsideWheelSamples']+=1
            materials[str((w.get('material1'),w.get('material2')))]+=1
    for name in contacts:loaded_materials[name]+=dt
    if grass:
        if grass_current is None:grass_current=dict(startSim=t,endSim=t,seconds=0,startNode=r.get('nearestNodeId'),endNode=r.get('nearestNodeId'),wheels=[])
        grass_current['endSim']=t;grass_current['seconds']+=dt;grass_current['endNode']=r.get('nearestNodeId');grass_current['wheels']=sorted(set(grass_current['wheels'])|set(grass))
    elif grass_current:grass_intervals.append(grass_current);grass_current=None
    if found:
        loaded=[x for x in found if x['loadedFresh']]
        counts['outsideAnyWheelSeconds']+=dt
        if loaded:counts['outsideLoadedFreshWheelSeconds']+=dt
        if any(x['junction'] for x in found):counts['outsideJunctionSeconds']+=dt
        if current is None:current=dict(startSim=t,endSim=t,seconds=0,worst=min(found,key=lambda x:x['clearanceM']),loadedFresh=False,wheels=[])
        current['endSim']=t;current['seconds']+=dt;current['loadedFresh']|=bool(loaded)
        current['wheels']=sorted(set(current['wheels'])|{x['wheel'] for x in found})
        if min(x['clearanceM'] for x in found)<current['worst']['clearanceM']:current['worst']=min(found,key=lambda x:x['clearanceM'])
    elif current:
        intervals.append(current);current=None
if current:intervals.append(current)
if grass_current:grass_intervals.append(grass_current)
result=dict(capture=str(a.capture),untilSim=last,counts=dict(counts),worst=worst,outsideMaterialPairs=dict(materials),intervals=intervals,
    loadedFreshContactMaterialSeconds=dict(loaded_materials),loadedGrassIntervals=grass_intervals,materialNames=material_names,
    sourceHashes={str(profile_path.relative_to(root)):hashlib.sha256(profile_path.read_bytes()).hexdigest(),str(provider_path.relative_to(root)):hashlib.sha256(provider_path.read_bytes()).hexdigest()},limitation=__doc__)
if a.materials_path:result['materialSource']={str(a.materials_path):hashlib.sha256(a.materials_path.read_bytes()).hexdigest()}
a.output.write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({k:v for k,v in result.items() if k not in ('intervals','loadedGrassIntervals','sourceHashes','limitation','materialNames')},indent=2))
