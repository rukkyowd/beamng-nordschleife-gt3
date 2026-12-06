"""Exercise the garage intent record: clamping, version guard, round trip.

Loads the real ``gt3SessionFlow`` module against an in-memory file store, so the
test sees exactly what the game would read and write, and no user settings are
touched.

Usage: python tools/test_gt3_session_intent.py
Exit: 0 all cases pass, 1 otherwise.
"""
import sys
from pathlib import Path

from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]

lua = LuaRuntime()
lua.execute("local a = ...; package.path = a..'/lua/common/?.lua;'..a..'/lua/ge/extensions/?.lua;'..package.path",
            ROOT.as_posix())
lua.execute('''
local store = {}
function jsonReadFile(path) return store[path] end
function jsonWriteFile(path, value) store[path] = value; return true end
function storeClear() store = {} end
function storeRaw(path, value) store[path] = value end
function log() end
function check(ok, message)
  if not ok then error(message or 'failed', 0) end
end
''')
lua.globals().Flow = lua.execute((ROOT / 'lua/ge/extensions/gt3SessionFlow.lua').read_text())

failures = []


def case(name, body):
    try:
        lua.execute(body)
        print('PASS ' + name)
    except Exception as exc:  # lupa raises LuaError with the message
        print('FAIL %s - %s' % (name, exc))
        failures.append(name)


case('defaults with no record', '''
storeClear()
local i = Flow.readIntent()
check(type(i.setup) == 'table', 'setup is not a table')
check(next(i.setup) == nil, 'default setup is not empty')
check(i.camera == 'pit', 'default camera is not pit: '..tostring(i.camera))
check(i.driverMode == 'human', 'default driver is not human: '..tostring(i.driverMode))
check(i.driverProfile == true, 'the default should be the Driver HUD')
check(i.gridSlot == nil, 'default grid slot is not nil')
''')

case('clamps and drops invalid setup values', '''
storeClear()
Flow.writeIntent({setup={frontPressure=30, wing=99, tc='x', fuel=0}, gridSlot=14,
  camera='gantry', driverMode='ai', driverProfile=true})
local i = Flow.readIntent()
check(i.setup.frontPressure == 30, 'valid pressure was dropped')
check(i.setup.wing == nil, 'out-of-range wing was kept')
check(i.setup.tc == nil, 'non-numeric tc was kept')
check(i.setup.fuel == nil, 'out-of-range fuel was kept')
check(i.gridSlot == 14, 'grid slot lost: '..tostring(i.gridSlot))
check(i.camera == 'gantry', 'camera lost: '..tostring(i.camera))
check(i.driverMode == 'ai', 'driver choice lost: '..tostring(i.driverMode))
check(i.driverProfile == true, 'driver profile lost')
''')

case('unknown version falls back to defaults', '''
storeClear()
storeRaw('settings/gt3-session-intent.json', {version=0, setup={wing=8}, driverMode='ai'})
local i = Flow.readIntent()
check(i.driverMode == 'human', 'unversioned record was trusted')
check(i.setup.wing == nil, 'unversioned setup was trusted')
''')

case('unknown camera and driver fall back', '''
storeClear()
Flow.writeIntent({camera='orbit', driverMode='robot'})
local i = Flow.readIntent()
check(i.camera == 'pit', 'unknown camera kept: '..tostring(i.camera))
check(i.driverMode == 'human', 'unknown driver kept: '..tostring(i.driverMode))
''')

case('frame camera round trips', '''
storeClear()
Flow.writeIntent({camera='frame'})
local i = Flow.readIntent()
check(i.camera == 'frame', 'frame camera lost: '..tostring(i.camera))
''')

case('grid slot is rounded down and rejected below one', '''
storeClear()
Flow.writeIntent({gridSlot=3.7})
local i = Flow.readIntent()
check(i.gridSlot == 3, 'grid slot not floored: '..tostring(i.gridSlot))
storeClear()
Flow.writeIntent({gridSlot=0})
i = Flow.readIntent()
check(i.gridSlot == nil, 'grid slot 0 kept')
''')

case('only fields that differ become changes', '''
local changes = Flow.intentChanges({frontPressure=30, rearPressure=29, wing=8},
  {setup={frontPressure=30, wing=6}})
check(changes.frontPressure == nil, 'unchanged field became a change')
check(changes.rearPressure == nil, 'untouched field became a change')
check(changes.wing == 6, 'changed field was dropped')
check(Flow.intentChanges(nil, {setup={wing=6}}).wing == nil, 'nil setup produced a change')
''')

case('full round trip', '''
storeClear()
local all = {fuel=40, bias=60, tc=7, abs=3, frontPressure=29, rearPressure=29, wing=8}
Flow.writeIntent({setup=all, gridSlot=10, camera='trackside', driverMode='ai',
  driverProfile=true, lastRun={finishPos=7, bestLap=468.412}})
local i = Flow.readIntent()
for key, value in pairs(all) do
  check(i.setup[key] == value, 'round trip lost '..key)
end
check(i.gridSlot == 10, 'round trip lost the grid slot')
check(i.camera == 'trackside', 'round trip lost the camera')
check(i.driverMode == 'ai', 'round trip lost the driver choice')
check(i.driverProfile == true, 'round trip lost the driver profile')
check(i.lastRun and i.lastRun.finishPos == 7 and i.lastRun.bestLap == 468.412, 'round trip lost the last run')
''')

if failures:
    print('\n%d case(s) failed' % len(failures))
    sys.exit(1)
print('\nall cases passed')
sys.exit(0)
