"""Real provider: road clearance alone cannot retain an over-tight return."""
import runpy
from pathlib import Path
root=Path(__file__).resolve().parents[1]
fixture=runpy.run_path(str(root/'tools/test_gt3_ego_connection_anchor.py'))
lua=fixture['lua']
lua.execute('''
local anchor=surface.sampleAtStation(100)
local delta={anchor.left[1]*2,anchor.left[2]*2}
local derivative={0,0}
local old=surface.selectConnection(anchor,delta,derivative,20,6)
assert(old.feasible and old.length<=34,'fixture supplies a short road-clear return')
local context={speedSq=2500,conditionScale=1,frictionMult=1,gripReserve=.95}
local physical=surface.selectConnection(anchor,delta,derivative,20,6,context)
assert(physical.feasible and physical.forceChecked and physical.forceFeasible,'choose a return that fits both road and current tyre budget')
assert(physical.length>60 and physical.peakForceUtilization<=1,'expand horizon when the old 60m candidate set cannot carry speed')
assert(physical.minimumNormalLoadG>=surface.profile.minimumNormalLoadG,'normal load floor remains mandatory')
local held=surface.selectConnection(anchor,delta,derivative,40,physical.length,context)
assert(held.length==physical.length and held.forceFeasible,'retain a physically feasible prior curve without length chatter')
local cold={speedSq=2500,conditionScale=.6,frictionMult=1,gripReserve=.95}
local impossible=surface.selectConnection(anchor,delta,derivative,20,6,cold)
assert(impossible.feasible and not impossible.forceFeasible and impossible.peakForceUtilization>1,'infeasible current speed stays explicit; do not invent tyre authority')
local absent=surface.selectConnection(anchor,delta,derivative,20,6)
assert(absent.length==old.length and not absent.forceChecked and absent.forceFeasible==nil,'unrequested legacy selection stays unchanged and does not claim force validation')
local fast=surface.selectConnection(anchor,{0,0},{0,0},30,30)
assert(fast.length==30 and fast.minimumStrictClearance>=.35,'reuse the verified join when speed and clearance agree')
local checked=surface.selectConnection(anchor,{0,0},{0,0},30,30,context)
assert(checked.length==30 and checked.forceFeasible,'reusable joins still pay the force check')
local retuned=surface.selectConnection(anchor,{0,0},{0,0},40,6,context)
assert(retuned.length>=20 and retuned.forceFeasible,'a launch-length join cannot stick at race speed')

''')
print('PASS force-feasible horizon expansion, rejection of sticky sharp return, feasible hysteresis, reduced-grip failure and legacy selection')
