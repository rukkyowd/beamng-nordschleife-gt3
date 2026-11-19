"""Optional racing hooks never trigger BeamNG's extension autoloader in the driving loop."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
lua=LuaRuntime(unpack_returned_tuples=True)
lua.execute('''
package.preload['gt3/peregrinus/pereCommon']=function() return {} end
package.preload['socket']=function() return {} end
package.preload['csvlib']=function() return {} end
extensions=setmetatable({},{__index=function() error('missing optional extension was autoloaded') end})
obj={getId=function() return 42 end}
''')
module=lua.execute((Path(__file__).resolve().parents[1]/'lua/common/gt3/peregrinus/pereAiModule.lua').read_text())
lua.globals().hooks=module
lua.execute('''
hooks.state.raceMode='on'
local params={}
local avoid=hooks.getAvoidanceScale(params)
local corridor=hooks.getTrafficCorridorFactor(params)
for i=1,10000 do
 assert(hooks.getAvoidanceScale(params)==avoid)
 assert(hooks.getTrafficCorridorFactor(params)==corridor)
 assert(hooks.getOBBWidthMultiplier(params)==.95)
end
extensions.peregrinusRacing_pereRacingManager={getDriverBoost=function(id) assert(id==42);return 'side_by_side' end}
assert(hooks.getAvoidanceScale(params)==avoid*.3)
assert(hooks.getTrafficCorridorFactor(params)==corridor*.5)
assert(hooks.getOBBWidthMultiplier(params)==.75)
''')
print('PASS 30000 missing-optional-hook calls without autoload; installed hook behavior retained')
