"""Measured course progress, order, launch/finish wraps and recovery discontinuities."""
import math
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
module=lua.execute((root/'lua/common/gt3/raceProgress.lua').read_text())
# Long segments and unequal lengths prevent node-count scaling from passing.
nodes=lua.table_from([{'pos': {'x':x,'y':y,'z':0}} for x,y in [(0,0),(300,0),(300,200),(0,200)]],recursive=True)
t=module.new(nodes)
def sample(i,x,y):
    return t.update(t,i,lua.table_from({'x':x,'y':y,'z':0}))
assert t.length==1000
p,lap,_=sample(1,0,10)
assert p==-10 and lap==1  # Grid is behind start, not nearly one lap ahead.
p,lap,_=sample(1,10,0)
assert p==10 and lap==1  # Launch crossing is not a completed lap.
p2,_,_=sample(2,20,0)
assert p2-p==10
for x,y in [(80,0),(160,0),(240,0),(300,0),(300,80),(300,160),(300,200),(220,200),(140,200),(60,200),(0,200),(0,120),(0,40),(10,0)]:
    p,lap,reset=sample(1,x,y)
    assert not reset
assert p==1010 and lap==2
assert sample(1,10,0)[0]==1010  # Repeated HUD/traffic reads cannot add laps.
p,lap,reset=sample(1,300,200)
assert reset and lap==2  # Teleport is recorded, never counted as finish crossing.
print('PASS measured metre gaps, grid ordering, complete-lap wrap, duplicate reads and teleport detection')

lua.execute("package.path=.....'/lua/common/?.lua;'..package.path",root.as_posix())
lua.execute('function log() end; function jsonReadFile() return nil end')
factory=lua.execute((root/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua').read_text())
lua.globals().c=factory()
lua.globals().nodes=nodes
lua.execute('''
c.cachedNodes=nodes;c.progressTracker=require('gt3/raceProgress').new(nodes)
c.aiVehIds={1,2};c.raceActive=true;c.raceClock=123.4
local positions={[1]={x=100,y=0,z=0},[2]={x=95,y=0,z=0}}
be={getObjectByID=function(_,id) return {
 getPosition=function() return positions[id] end,
 getVelocity=function() return {length=function() return 10 end} end} end}
c:updateRacecraft()
assert(c.racecraftState[1].defending and c.racecraftState[2].attacking)
assert(math.abs(c.racecraftState[2].gapAhead-.5)<1e-8)
local a,t,s=c:applyRacecraftModifiers(1.28,1.9,1.1,{drafting=true,attacking=true,defending=true})
assert(a==1.28 and t==1.9 and s==1.1,'battle cannot invent a tyre-force budget or reduce calibrated clearance')
local hud=c:getRaceState()
assert(hud.vehicles[1].id==1 and hud.raceTime==123.4)
assert(math.abs(hud.vehicles[2].gapToLeader-.5)<1e-8)
''')
print('PASS production racecraft/HUD metre gaps, simulation clock, positions and calibrated battle settings')
