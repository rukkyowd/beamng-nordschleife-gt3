from pathlib import Path
from lupa.luajit21 import LuaRuntime
l=LuaRuntime();l.globals().r=l.execute(Path('lua/common/gt3/nativeRaceRoute.lua').read_text(encoding='utf-8-sig'))
l.execute('''
local input={'aiRoad38','middle','aiRoad36'}
local result=r.closed(input)
assert(#result==4 and result[1]==result[#result],'native loop activation requires repeated endpoint')
assert(#input==3 and input[3]=='aiRoad36','racepath data must remain unchanged')
local twice=r.closed(result)
assert(#twice==4,'closed paths never accumulate duplicate endpoints')
assert(r.closed(nil)==nil and r.closed({'only'})==nil,'incomplete paths cannot start a race loop')
''')
print('PASS native loop closure, input preservation, idempotence and incomplete-path handling')

source=Path('lua/vehicle/gt3/nativeAi.lua').read_text(encoding='utf-8')
start=source.index('    if noOfLaps > 1 and ((wpList')
end=source.index('    speedProfile =',start)
l.globals().nativeLoop=l.execute('return function(wpList,noOfLaps) local loopPath=false;local manualPath=nil\n'+source[start:end]+'\nreturn loopPath end')
l.execute("local a={'aiRoad38','middle','aiRoad36'};assert(not nativeLoop(a,3));assert(nativeLoop(r.closed(a),3));assert(not nativeLoop(r.closed(a),1))")
print('PASS real native multi-lap activation condition with closed mission waypoints')
