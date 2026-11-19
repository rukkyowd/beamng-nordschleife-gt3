"""Regression for launch exceptions silently leaving stock AI running."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.execute("package.path=.....'/lua/common/?.lua;'..package.path",root.as_posix())
lua.execute("function log() end; function jsonReadFile() return nil end")
factory=lua.execute((root/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua').read_text())
lua.globals().c=factory()
lua.execute("""
assert(type(c.stuckState)=='table' and c.watchdogTimer==0)
local held=0
c.stageGrid=function(self) self.raceActive=false;held=held+1 end
c.launchRaceChecked=function(self) self.raceActive=true;error('injected launch failure') end
c:startRaceLaunch()
assert(not c.raceActive and c.launchError:find('injected launch failure') and held==1)
c:onUpdate(.02,.02,.02)
assert(held==2 and not c.raceActive)
c:resetState()
assert(c.launchError==nil and next(c.stuckState)==nil)
c.launchRaceChecked=function(self) self.raceActive=true;self.stuckState[101]={} end
c:startRaceLaunch()
assert(c.raceActive and c.stuckState[101])
""")
print('PASS: initialized watchdog, successful launch, failed launch held, failure latched until reset')
