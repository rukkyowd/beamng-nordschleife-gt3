"""Spawn one fitted shutter at the map doorway and take one view from the apron."""
import base64
import json
import math
import time
from beamng_native_mcp import call, rpc

SPAWN = (-539.882141, -2367.540283, 392.402618)
F = (0.708531141, -0.705679536)
R = (-0.705679536, -0.708531141)
PATH = '/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/deco_bay_v2.prefab'

cam = (SPAWN[0] + F[0] * 9 + R[0] * -0.65,
       SPAWN[1] + F[1] * 9 + R[1] * -0.65,
       394.45)
yaw = math.atan2(-F[0], -F[1])
q = (0, 0, math.sin(yaw / 2), math.cos(yaw / 2))

print('clean', call('run_lua', {'code': '''
for _, entry in ipairs(scenetree.findClassObjects('TSStatic') or {}) do
  local obj = type(entry) == 'string' and scenetree.findObject(entry) or entry
  if obj then
    local ok, shape = pcall(obj.getField, obj, 'shapeName', 0)
    if ok and type(shape) == 'string' and shape:find('bay_slat.dae', 1, true) then
      pcall(function() obj:delete() end)
    end
  end
end
return jsonEncode({left = #scenetree.findClassObjects('TSStatic')})
'''}))
print('spawn', call('run_lua', {'code': f'''
package.loaded['gt3/bayDoor']=nil
local bd=require('gt3/bayDoor')
bd.reset()
return jsonEncode({{ok=bd.ensure('{PATH}'), status=bd.status()}})
'''}))
print('camera', call('set_free_camera', {'pos': {'x': cam[0], 'y': cam[1], 'z': cam[2]},
                                       'rot': {'x': q[0], 'y': q[1], 'z': q[2], 'w': q[3]},
                                       'fov': 65}))
time.sleep(1.2)
for attempt in range(6):
    res = rpc('tools/call', {'name': 'screenshot_image', 'arguments': {'scale': 0.85}})
    content = res.get('content', [])
    done = False
    for item in content:
        if item.get('type') == 'image':
            data = base64.b64decode(item['data'])
            open('baydoor.jpg', 'wb').write(data)
            print('image bytes', len(data))
            done = True
        elif item.get('type') == 'text':
            print('text', item['text'][:100])
    if done:
        break
    time.sleep(1.0)
