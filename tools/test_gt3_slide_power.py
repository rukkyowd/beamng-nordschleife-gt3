from pathlib import Path
from lupa.luajit21 import LuaRuntime
l=LuaRuntime();l.globals().p=l.execute(Path('lua/common/gt3/nativeSlidePower.lua').read_text(encoding='utf-8-sig'))
l.execute('''
for i=1,100 do assert(p.limit(1,6,.04)==1,'steady corner slip keeps full power') end
p.reset()
local previous=1
for i=1,40 do
 local value=p.limit(1,2+i*.15,.04)
 assert(previous-value<=.060001,'no abrupt power chop')
 previous=value
end
assert(previous<.4,'growing slide limits power before9deg spin threshold')
local held=previous
for i=1,12 do assert(p.limit(1,8,.04)<=held+.00001,'plateau cannot restore power during the same slide') end
for i=1,80 do previous=p.limit(1,2,.04) end
assert(previous==1,'grip recovery restores full power')
assert(p.limit(.1,2,.04)==.1,'never adds power')
assert(p.guard(.3,30,27,13)==0,'recovery cannot power a highspeed spin')
assert(p.guard(.3,4,3,1)==.3,'low-speed maneuver retained')
assert(p.guard(1,60,3,60)==1,'normal racing power retained')
p.reset()
for i=1,100 do assert(p.limit(1,(i%2==0 and 6 or -6),.04)==1,'alternating tracking corrections must not latch a power cut') end
''')
print('PASS steady-slip power, progressive growing-slide release, recovery and no added throttle')
