"""Monitor an authorized normal-planning lap; preserve evidence on completion/failure."""
import argparse
import json
import time
from pathlib import Path
from beamng_native_mcp import call


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--run',required=True);p.add_argument('--vehicle',required=True,type=int);p.add_argument('--damage-baseline',type=float);a=p.parse_args()
    user=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current'
    source=user/f'gt3_fulltelemetry_{a.run}_veh_{a.vehicle}.jsonl'
    out=Path('reports/fulltelemetry')/a.run;out.mkdir(parents=True,exist_ok=True)
    started=time.monotonic();last_poll=0;last_print=0;bad=None;result={'runId':a.run};maximum=0
    with (out/'external_validation.jsonl').open('a',encoding='utf-8') as external:
        while time.monotonic()-started<1800:
            if not source.exists():time.sleep(1);continue
            with source.open('rb') as f:f.seek(max(0,source.stat().st_size-50000));lines=f.read().splitlines()[1:]
            rows=[];ended=False
            for line in lines:
                try:r=json.loads(line)
                except ValueError:continue
                if r.get('type')=='sample':rows.append(r)
                if r.get('type')=='end':ended=True
            if not rows:time.sleep(1);continue
            r=rows[-1];maximum=max(maximum,r['nearestNodeId']);result['lastSample']=r
            if time.monotonic()-last_poll>=5:
                damage=call('get_vehicle_damage',{'id':a.vehicle}) if a.damage_baseline is not None else None
                result['lastDamage']=damage
                if damage and damage.get('damageSum',0)>a.damage_baseline+1000:
                    result['outcome']='damage_increase';break
                external.write(json.dumps({'utcEpoch':time.time(),'simTimeApprox':r['simTime'],'vehicleId':a.vehicle,'state':call('get_vehicle',{'id':a.vehicle})})+'\n');external.flush();last_poll=time.monotonic()
            if time.monotonic()-last_print>=30:
                print(json.dumps({k:r.get(k) for k in ['simTime','nearestNodeId','sectorName','speedKph','bodySlipAngleDeg','speedMode','safetyTargetSpeed']}),flush=True);last_print=time.monotonic()
            if ended:result['outcome']='capture_ended';break
            if r.get('speedMode') in ('set','limit','legal'):result['outcome']='speed_override_confounded';break
            if r['speedMps']>10 and abs(r.get('bodySlipAngleDeg') or 0)>35:
                if bad is None:bad=r['simTime']
                if r['simTime']-bad>0.2:result['outcome']='high_slip_stop';break
            else:bad=None
            if maximum>1000 and r['nearestNodeId']<10 and r['simTime']>400:result['outcome']='lap_wrap';break
            time.sleep(1)
        else:result['outcome']='timeout'
    if result['outcome'] in ('high_slip_stop','lap_wrap','damage_increase'):
        call('pause_physics')
        call('run_lua',{'code':"local id=gameplay_missions_missionManager.getForegroundMissionId();local m=id and gameplay_missions_missions.getMissionById(id);if m and m.script and m.script.fullTelemetryRunId=="+json.dumps(a.run)+" then m.script:stopFullTelemetry('validation_"+result['outcome']+"') end;return 'telemetry stop requested'"})
    (out/'validation_status.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
    print(json.dumps({'runId':a.run,'outcome':result['outcome']}),flush=True)


if __name__=='__main__':main()
