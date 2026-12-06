"""Guard the driver-ownership stamp and where it can change.

``isAllAi()`` used to be a constant; it is now a per-session stamp that the
rolling start flips at the green flag. Two things can silently go wrong: the
stamp is moved somewhere other than the launch and the green flag, or a new
``isAllAi()`` call site is added without deciding whether it means "all-AI
exhibition" or "this car is AI-driven right now".

Usage: python tools/test_gt3_driver_mode.py
Exit: 0 all cases pass, 1 otherwise.
"""
import sys
from pathlib import Path

from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua'
FLOW = ROOT / 'lua/ge/extensions/gt3SessionFlow.lua'

# Every call site, classified in docs/STATE.md. Adding a site means deciding what
# it means, so this number is deliberately a tripwire.
CALL_SITES = 9

failures = []


def check(ok, message):
    if ok:
        return
    failures.append(message)
    print('FAIL ' + message)


def region(text, start_marker, end_marker='\nfunction '):
    start = text.index(start_marker)
    end = text.index(end_marker, start + len(start_marker))
    return text[start:end]


def main():
    script = SCRIPT.read_text(encoding='utf-8')
    flow = FLOW.read_text(encoding='utf-8')

    check('ALL_AI_MODE' not in script, 'ALL_AI_MODE is still in the mission script')
    check('local ALL_AI_EXHIBITION=false' in script, 'ALL_AI_EXHIBITION is not defined')
    check('function C:setPlayerDriver(mode)' in script, 'setPlayerDriver is missing')

    live_calls = [line for line in script.splitlines()
                  if ':isAllAi()' in line and not line.lstrip().startswith('--')
                  and 'function C:isAllAi' not in line]
    check(len(live_calls) == CALL_SITES,
          'isAllAi() is called %d times, expected %d - classify the new site in docs/STATE.md'
          % (len(live_calls), CALL_SITES))

    launch = region(script, 'function C:launchRaceChecked')
    check("setPlayerDriver('ai')" in launch, 'a launch no longer stamps the player car to AI')

    green = region(flow, 'function C:greenFlag')
    check("setPlayerDriver('human')" in green, 'the green flag no longer returns ownership')
    check("(self.driverMode or 'human') == 'human'" in green,
          'the green flag does not respect the garage driver choice')

    # Behaviour of the stamp itself. The two functions are sliced out of the real
    # script so the test cannot drift from the code it is guarding.
    start = script.index('function C:setPlayerDriver')
    stop = script.index('function C:isAllAi()', start)
    end = script.index('\nend', stop) + len('\nend')
    piece = script[start:end]

    lua = LuaRuntime()
    lua.execute('''
local C = {}
C.__index = C
local log = function() end
local ALL_AI_EXHIBITION = false
local check = function(ok, message) if not ok then error(message or 'failed', 0) end end
''' + piece + '''
local car = setmetatable({}, C)
check(car:isAllAi() == true, 'an unstamped car is not AI-driven')
car:setPlayerDriver('human')
check(car:isAllAi() == false, 'the human did not take ownership')
car:setPlayerDriver('ai')
check(car:isAllAi() == true, 'the AI did not take ownership back')
car:setPlayerDriver('nonsense')
check(car:isAllAi() == true, 'an unknown mode did not fall back to AI')
check(car.playerDriver == 'ai', 'an unknown mode was stored as-is')
''')

    if failures:
        print('\n%d check(s) failed' % len(failures))
        return 1
    print('PASS driver mode stamp, green-flag handoff, %d classified call sites' % CALL_SITES)
    return 0


if __name__ == '__main__':
    sys.exit(main())
