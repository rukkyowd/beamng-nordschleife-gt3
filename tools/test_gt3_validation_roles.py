"""Actual harness parking respects human and all-AI mission enrollment."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
source=(Path(__file__).resolve().parent/'run_gt3_recovery_check.py').read_text()
start=source.index('    local function park(self)')
end=source.index('    park(s)',start)
lua=LuaRuntime()
lua.execute('''
local player={commands=0,active=1}
function player:queueLuaCommand(code) self.commands=self.commands+1 end
function player:setActive(value) self.active=value end
function player:getID() return 10 end
local opponent={getID=function()return 20 end}
be={getObjectByID=function(self,id)return id==10 and player or opponent end,
 enterVehicle=function(self,slot,vehicle)self.focus=vehicle:getID() end}
''' + source[start:end] + '''
local human={playerVehicleId=10,aiVehIds={20,30},raceActive=false}
park(human);assert(player.commands==1 and player.active==1,'park human while staging')
human.raceActive=true;park(human)
assert(player.active==0 and be.focus==20,'only isolated human is deactivated after green')
player.commands=0;player.active=1;be.focus=nil
local allAi={playerVehicleId=10,aiVehIds={20,30,10},raceActive=false}
park(allAi);assert(player.commands==0 and player.active==1,'enrolled AI player is never frozen')
allAi.raceActive=true;park(allAi)
assert(player.commands==0 and player.active==1 and be.focus==20,'spectating preserves every enrolled AI racer')
''')
print('PASS actual validation role handling: human isolation and all-AI enrollment')
