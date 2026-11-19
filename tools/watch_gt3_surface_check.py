"""Bounded live check with parallel external samples and pause on failure/end."""
import argparse
import json
import time
from pathlib import Path
from beamng_native_mcp import call

def tail_sample(path):
    if not path.exists():return None
    with path.open('rb') as f:
        f.seek(max(0,path.stat().st_size-500000));lines=f.read().splitlines()[1:]
    for line in reversed(lines):
        try:r=json.loads(line)
        except ValueError:continue
        if r.get('type')=='sample':return r

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--vehicle',type=int,required=True)
    p.add_argument('--seconds',type=float,default=40);p.add_argument('--damage-baseline',type=float,default=.608)
    p.add_argument('--require-surface',action='store_true')
    p.add_argument('--require-line',action='store_true')
    a=p.parse_args()
    for _ in range(40):
        state=call('run_lua',{'code':"local id=gameplay_missions_missionManager.getForegroundMissionId();local m=id and gameplay_missions_missions.getMissionById(id);local s=m and m.script;return jsonEncode({run=s and s.fullTelemetryRunId,active=s and s.raceActive,ids=s and s.fullTelemetryIds})"})
        if state.get('active') and a.vehicle in (state.get('ids') or []):break
        time.sleep(.25)
    else:
        call('pause_physics');raise SystemExit('Capture did not become active; physics paused')
    run=state['run'];folder=Path('reports/surface_model/runtime')/run;folder.mkdir(parents=True,exist_ok=True)
    source=Path.home()/f'AppData/Local/BeamNG/BeamNG.drive/current/gt3_fulltelemetry_{run}_veh_{a.vehicle}.jsonl'
    start=time.monotonic();outcome='bounded_check_complete';latest=None
    progressAt=start;previousSim=None
    try:
        with (folder/'external.jsonl').open('a') as out:
            while time.monotonic()-start<a.seconds:
                latest=tail_sample(source)
                if latest and latest.get('simTime')!=previousSim:
                    previousSim=latest['simTime'];progressAt=time.monotonic()
                if time.monotonic()-progressAt>10:
                    outcome='missing_or_stale_telemetry';break
                damage=call('get_vehicle_damage',{'id':a.vehicle})
                external=call('get_vehicle',{'id':a.vehicle})
                out.write(json.dumps(dict(epoch=time.time(),state=external,damage=damage,sampleSimTime=latest and latest['simTime']))+'\n');out.flush()
                if damage.get('damageSum',0)>a.damage_baseline+1000:outcome='damage_increase';break
                if latest:
                    print(json.dumps({k:latest.get(k) for k in ['simTime','nearestNodeId','sectorName','speedKph','bodySlipAngleDeg','surfacePlannerMode','surfaceForceEnabled','surfaceCenterReserveM']}),flush=True)
                    if latest['speedMps']>10 and abs(latest.get('bodySlipAngleDeg') or 0)>30:outcome='large_slip';break
                    if a.require_surface and time.monotonic()-start>5 and not (latest.get('surfaceLineEnabled') and latest.get('surfaceForceEnabled')):outcome='surface_not_active';break
                    if a.require_line and time.monotonic()-start>5 and not (latest.get('surfaceLineEnabled') and not latest.get('surfaceForceEnabled')):outcome='line_only_not_active';break
                time.sleep(2)
    except Exception as error:
        outcome='observation_error';print(str(error),flush=True)
    finally:
        try:call('pause_physics')
        except Exception as error:
            outcome='observation_error';print('Could not pause disconnected simulator: '+str(error),flush=True)
    if latest is None and outcome=='bounded_check_complete':outcome='missing_or_stale_telemetry'
    result=dict(run=run,vehicle=a.vehicle,outcome=outcome,lastSample=latest)
    (folder/'status.json').write_text(json.dumps(result,indent=2))
    print(json.dumps(dict(run=run,vehicle=a.vehicle,outcome=outcome)),flush=True)
