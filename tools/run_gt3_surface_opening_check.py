"""Isolate staged AI, arm the physical model and monitor immediately on green."""
import argparse
from pathlib import Path
import subprocess
import sys
import time
from beamng_native_mcp import call

ROOT=Path(__file__).resolve().parents[1]
def lua(name):return call('run_lua',{'code':(ROOT/'tools'/name).read_text()})

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--seconds',type=float,default=30);p.add_argument('--native',action='store_true');p.add_argument('--line-only',action='store_true');p.add_argument('--corridor',action='store_true');p.add_argument('--warm',action='store_true');p.add_argument('--direct-line',action='store_true');p.add_argument('--reactive-pedals',action='store_true');p.add_argument('--calibrated-steering',action='store_true');a=p.parse_args()
    if a.native and a.line_only:p.error('--native and --line-only are mutually exclusive')
    for _ in range(120):
        state=lua('inspect_gt3_surface_runtime.lua')
        if not state.get('pendingTask') and not state.get('raceActive') and state.get('aiVehicles') and state.get('buttons'):break
        time.sleep(.25)
    else:raise SystemExit('Staged grid not ready')
    verified=call('run_lua',{'code':"local id=gameplay_missions_missionManager.getForegroundMissionId();local m=assert(gameplay_missions_missions.getMissionById(id));local s=assert(m.script);local model=jsonReadFile('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json');local c=s:loadSurfaceModelContext();assert(c.mapVerified and c.sourceHash==model.sourceHashes['line_candidate.json'],'Stale or invalid model context');return jsonEncode({hash=c.sourceHash,reference=model.lineReference,baseline=model.restoredBaseline and model.restoredBaseline.id})"})
    legacy=verified.get('reference')=='legacy_baseline' and verified.get('baseline')=='650_20261110'
    assert legacy or verified.get('reference')=='front',verified
    if legacy and (a.calibrated_steering or a.corridor):
        p.error('Restored 6:50 baseline excludes calibrated steering and newer corridor overrides')
    print({'verifiedModel':verified},flush=True)
    isolated=lua('isolate_gt3_ai.lua');vehicle=isolated['observedAI']
    print(isolated,flush=True)
    if a.warm:
        print(call('run_lua',{'code':f"local v=assert(be:getObjectByID({vehicle}));v:queueLuaCommand([[local t=extensions.luukstyrethermalsandwear;assert(t and t.preheatTyres,'Tire preheat API unavailable');t.preheatTyres('soaked')]]);return 'Diagnostic operating-temperature tire preparation requested'"}),flush=True)
    call('step_physics',{'steps':20})
    baseline=call('get_vehicle_damage',{'id':vehicle})['damageSum']
    assert baseline<10,baseline
    arm=(ROOT/'tools/arm_gt3_surface_check.lua').read_text()
    if a.native:arm=arm.replace('gt3SurfaceLineEnabled=true,gt3SurfaceForceEnabled=true','gt3SurfaceLineEnabled=false,gt3SurfaceForceEnabled=false')
    if a.line_only:arm=arm.replace('gt3SurfaceForceEnabled=true','gt3SurfaceForceEnabled=false')
    if a.corridor:arm=arm.replace('gt3SurfaceForceEnabled=false','gt3SurfaceForceEnabled=false,gt3EnforceFinalCorridor=true')
    switches='gt3SurfaceConnectionEnabled='+str(not legacy and not a.direct_line).lower()+',gt3SurfaceBrakeFeedforwardEnabled='+str(not legacy and not a.reactive_pedals).lower()+','
    switches+='gt3SurfaceSteeringEnabled='+str(a.calibrated_steering).lower()+','
    arm=arm.replace('gt3SurfaceLineEnabled=',switches+'gt3SurfaceLineEnabled=')
    print(call('run_lua',{'code':arm}),flush=True)
    print(lua('start_observed_gt3_grid.lua'),flush=True)
    call('resume_physics')
    try:
        subprocess.run([sys.executable,str(ROOT/'tools/watch_gt3_surface_check.py'),'--vehicle',str(vehicle),
            '--seconds',str(a.seconds),'--damage-baseline',str(baseline)]+([] if a.native else ['--require-line'] if a.line_only else ['--require-surface']),check=True)
    finally:
        try:call('pause_physics')
        except Exception as error:print('Simulator unavailable at check end: '+str(error),flush=True)
