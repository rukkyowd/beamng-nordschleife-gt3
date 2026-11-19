"""Execute session restoration against conflicting startup writes and UI speed overrides."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1]
source = (root / 'lua/vehicle/gt3/nativeAi.lua').read_text()
start = source.index('function M._applyGt3SessionSettings()')
end = source.index('\nlocal function dumpParameters()', start)
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute('''
local aggression
M={mode='manual',extAggression=2,raceMode='off',speedMode='set',routeSpeed=55}
parameters={gt3RaceEnabled=true,gt3SessionAggression=1.28,gt3SessionTurnForce=1.9,turnForceCoef=4}
pereAiModule={state={raceMode='off'}}
function setAggressionInternal() aggression=M.extAggression end
function observedAggression() return aggression end
''')
lua.execute(source[start:end] + '\nrestore=M._applyGt3SessionSettings')
lua.execute('''
restore()
assert(M.extAggression==1.28 and observedAggression()==1.28 and parameters.turnForceCoef==1.9)
assert(M.raceMode=='on' and M.speedMode=='set' and M.routeSpeed==55)
assert(pereAiModule.state.raceMode=='on')
parameters.gt3SessionAggression=1.42;parameters.gt3SessionTurnForce=2.1
M.extAggression=2;parameters.turnForceCoef=4;restore()
assert(observedAggression()==1.42 and parameters.turnForceCoef==2.1)
parameters.gt3RaceEnabled=false;M.extAggression=.4;parameters.turnForceCoef=3;restore()
assert(M.extAggression==.4 and parameters.turnForceCoef==3)
parameters.gt3RaceEnabled=true;M.mode='disabled';restore()
assert(M.mode=='disabled' and M.extAggression==.4)
''')
update = source[source.index('local function updateGFX(dtGFX)'):]
assert update.index('M._applyGt3SessionSettings()') < update.index('if mapData ~= mapmgr.mapData')
lua.execute('assert(loadstring(...))', source)
print('PASS session ownership before planning, sector changes, UI speed preservation, stop and disabled AI')
