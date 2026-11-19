"""Production Lua behavioral tests and real-ribbon CPU benchmark (not live BeamNG)."""
from pathlib import Path
import json
import time
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1]
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute("package.path='./lua/common/?.lua;'..package.path")
lua.execute((root/'tools/test_gt3_trajectory.lua').read_text(encoding='utf8'))
model = json.loads((root/'levels/gheo_nordschleife_2026/scenarios/gt3_ai_model.json').read_text())
lua.globals().model = lua.table_from(model, recursive=True)
started = time.perf_counter()
lua.execute('''
local T=require('gt3/raceTrajectory');local B=require('gt3/racePlanner');local p=require('gt3/raceProfiles').resolve(1)
local track=assert(B.build(model));local ticks=0
for i=1,#track.samples,8 do
 local s=track.samples[i]
 local ego={id=1,pos=s.pos,pr={index=i,along=0,sample=s,station=s.station,lateral=0,height=0},
  speed=45,progress=45,lateralSpeed=0,halfWidth=1.08,halfLength=2.35,dir=s.tangent,left=s.left,slipAngle=0,yawRate=45*s.kappa}
 local others={}
 for j=1,5 do others[j]={id=j+1,pr={station=s.station+25*j,lateral=(j%2)*3-1.5},
  speed=40,progress=40,lateralSpeed=0,halfWidth=1.08,halfLength=2.35} end
 local plan,path=T.step(track,T.newState(),ego,others,p,0.02,true,{})
 assert(plan.brakeEnvelope==plan.brakeEnvelope and plan.brakeEnvelope>=0 and plan.brakeEnvelope<=p.maxSpeed)
 assert(plan.throttle>=0 and plan.throttle<=1 and plan.brake>=0 and plan.brake<=1 and math.abs(plan.steering)<=1)
 ticks=ticks+1
end
_ticks=ticks
''')
print(f'PASS real ribbon + 5 opponents: {lua.globals()._ticks} samples, '
      f'{(time.perf_counter()-started)*1000/lua.globals()._ticks:.3f} ms/car tick offline')
