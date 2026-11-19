"""Load Nordschleife and wait for it to be ready."""
import sys, time
sys.path.insert(0, 'tools')
from beamng_native_mcp import call

probe = call('run_lua', {'code': """
local names=core_levels.getLevelPaths and core_levels.getLevelPaths('gheo_nordschleife_2026')
local out={}
for i,p in ipairs(names) do out[i]=tostring(p) end
return jsonEncode(out)
"""})
print(probe)
