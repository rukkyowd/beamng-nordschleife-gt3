"""Source-backed KTS compensation separation; no physics settings are changed."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1];lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().budget=lua.execute((root/'lua/common/gt3/nativeTirePeakBudget.lua').read_text())
source=(root/'reports/pace_stability_recovery/tyre_authority/luukstyrethermalsandwear_reference.lua').read_text()
start=source.index('M._modelOwnedGripCurve.evaluatePatchRatio = function(')
end=source.index('\nM._sportSemiSlick.getFullSlideRatio',start)
lua.execute('M={_modelOwnedGripCurve={},_flashMemory={}}\n'+source[start:end])
lua.execute('''
for _,slow in ipairs({.6,.94,1.05})do
 for _,native in ipairs({.7,.8,.9})do
  local curve=M._modelOwnedGripCurve.evaluatePatchRatio('race',1,1,0,3,.9,native)
  assert(curve.correctionMultiplier>1 and curve.commandedPatchRatio<=1,'actual KTS function compensates native dry slip loss')
  local target=slow*curve.correctionMultiplier;local snapshot={schema=2,tyreGripTable={},wheelFlashGripState={}};local applied={}
  for id=0,3 do
   snapshot.tyreGripTable[id]=target
   snapshot.wheelFlashGripState[id]={modelCurveEnabled=true,modelCurveProfile='race',gripMultiplier=curve.correctionMultiplier}
   applied[id]=target
  end
  local result,info=budget.fromSnapshot(snapshot,applied)
  assert(info.available and math.abs(info.minimumBudgetMultiplier-slow)<1e-12,'preserve cold/wear/thermal/base uplift exactly once')
  assert(info.wheels.wheel_0.wheelId==0 and info.wheels.wheel_3.wheelId==3,'all wheel IDs survive object telemetry encoding')
  assert(target>slow and target*native<=slow,'raw applied factor can exceed peak base while effective native patch does not')
  applied[0]=.4;result,info=budget.fromSnapshot(snapshot,applied)
  assert(result[0]==.4,'fresh lower applied state remains authoritative')
  assert(snapshot.tyreGripTable[0]==target and snapshot.wheelFlashGripState[0].gripMultiplier==curve.correctionMultiplier,'read-only inputs')
 end
end
local snapshot={schema=2,tyreGripTable={},wheelFlashGripState={}};local applied={}
for id=0,3 do snapshot.tyreGripTable[id]=1.1;snapshot.wheelFlashGripState[id]={modelCurveEnabled=false,gripMultiplier=.8};applied[id]=1.1 end
local result,info=budget.fromSnapshot(snapshot,applied)
assert(info.available and result[0]==1.1,'do not remove an arbitrary multiplier when model compensation is disabled')
snapshot.tyreGripTable[0]=2;result,info=budget.fromSnapshot(snapshot,applied);assert(result==nil and info.reason=='missing_or_clamped_target')
result,info=budget.fromSnapshot({},applied);assert(result==nil and not info.available)
''')
print('PASS actual KTS curve compensation versus peak base, cold/wear/uplift preserved, immediate grip loss, read-only inputs and unsupported/clamped fallback')

lua.execute("""
local calls=0
local snapshot={schema=2,tyreGripTable={},wheelFlashGripState={}}
local thermal={_gripRefresh={applied={}}}
for id=0,3 do snapshot.tyreGripTable[id]=1.2;snapshot.wheelFlashGripState[id]={modelCurveEnabled=true,modelCurveProfile='race',gripMultiplier=1.5};thermal._gripRefresh.applied[id]=1.2 end
thermal.forzaRewindCaptureState=function()calls=calls+1;return snapshot end
local selected,info=budget.select(thermal,true,.02);assert(info.available and calls==1 and math.abs(selected[0]-.8)<1e-12)
thermal._gripRefresh.applied[0]=.4
selected,info=budget.select(thermal,true,.02);assert(calls==1 and selected[0]==.4 and info.snapshotAgeSeconds==.02)
selected,info=budget.select(thermal,true,1);assert(calls==2 and info.available)
thermal.forzaRewindCaptureState=function()error('unavailable')end
selected,info=budget.select(thermal,true,1);assert(not info.available and selected==thermal._gripRefresh.applied)
selected,info=budget.select(thermal,false,.02);assert(info.reason=='disabled' and selected==thermal._gripRefresh.applied)
""")
print('PASS cached snapshot cadence, immediate fresh loss, failed refresh and disabled fallback')
