"""Actual raw crest policy must not combine original heights with new lengths."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
lua=LuaRuntime();lua.globals().grip=lua.execute((Path(__file__).resolve().parents[1]/'lua/common/gt3/nativeGripPlanner.lua').read_text())
lua.execute('''
local function plan(shortened,corrected)
 local p={planCount=3,gt3SurfaceOriginalCrestGeometry=corrected}
 local z={0,1,1}
 for i=1,3 do p[i]={posOrig={x=(i-1)*10,y=0,z=z[i]},length=10} end
 p[1].length=shortened and .05 or math.sqrt(101)
 return p
end
local original,broken,corrected=plan(false,false),plan(true,false),plan(true,true)
grip.crestCaps(original,.5,math.huge)
grip.crestCaps(broken,.5,math.huge)
grip.crestCaps(corrected,.5,math.huge)
assert(corrected[2].gt3KzRaw==original[2].gt3KzRaw,'same original crest must have the same raw curvature')
assert(corrected[2].gt3CrestCapSq==original[2].gt3CrestCapSq,'mandatory original crest cap remains intact')
assert(corrected[2].gt3CrestCapSq<math.huge and corrected[2].gt3CrestCapSq>1000,'fixture retains a real finite crest limit')
assert(broken[2].gt3CrestCapSq<10,'fixture reproduces the false crawling limit')
-- Preserve the existing opt-out, and keep a real horizontal kink finite.
local kink=plan(true,true);kink[2].posOrig.y=2;kink[3].posOrig.y=6
for i=1,3 do kink[i].posOrig.z=0 end
grip.crestCaps(kink,.5,13)
assert(kink[2].gt3KhRaw>0 and kink[2].gt3CrestCapSq<math.huge)
local before=kink[2].gt3KhRaw;kink[1].length=50;kink[2].length=.0001
grip.crestCaps(kink,.5,13)
assert(kink[2].gt3KhRaw==before,'original kink geometry is independent of the reanchored driven edge')
''')
print('PASS original crest and kink geometry invariant under moved/shortened driven segments; real crest limits and legacy opt-out retained')
