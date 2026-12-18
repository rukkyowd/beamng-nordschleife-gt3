-- Numbered laps refer to the end of the lap on which the driver enters pit lane.
local lane=require('gt3/pitLane')
local M={}
function M.clean(raw,laps,first)
  local list,seen={},{}
  if type(raw)=='table' then
    for _,p in ipairs(raw) do
      if type(p)=='table' then
        local lap=tonumber(p.lap)
        if lap and lap==math.floor(lap) and lap>=(first or 1) and lap<(laps or 1) and not seen[lap] then
          local nextStop=lane.plan(p.litres,p.compound,p.repair)
          nextStop.lap=lap;seen[lap]=true;list[#list+1]=nextStop
        end
      end
    end
  end
  table.sort(list,function(a,b)return a.lap<b.lap end)
  return list
end
function M.current(s,c)
  local race=s.timingNode and s.timingNode.race
  local state=race and race.states and race.states[c.id]
  local t=s.script.progressTracker
  local p=t and t.cars and t.cars[c.id]
  return math.max(1,state and state.currentLap and state.currentLap+1
    or p and t.length>0 and math.floor((p.offset or 0)/t.length)+1 or c.lap or 1)
end
function M.nextStop(list,lap)
  for _,p in ipairs(list or {}) do if p.lap>=lap then return p end end
end
function M.save(s,laps,text)
  if not s or s.waiting or s.eventFormat=='qualifying' or laps~=s.raceLaps or laps<=1 then return end
  local racing=s.phase=='RACING'
  local c=racing and s.pits and s.pits.player
  if not racing and s.phase~='GARAGE_WARMUP' then return end
  if racing and (not c or (c.phase~='TRACK' and c.phase~='APPROACH')) then return end
  if type(text)~='string' or #text>128 then return end
  local entries={}
  for row in text:gmatch('[^,]+') do
    local lap,fuel,compound,repair=row:match('^(%d+):(%d+):(%a+):([01])$')
    if not lap or tonumber(lap)>=laps or tonumber(lap)<1 then return end
    entries[#entries+1]={lap=tonumber(lap),litres=tonumber(fuel),compound=compound,repair=repair=='1'}
  end
  local first=racing and math.max(M.current(s,c),(c.closedLap or 0)+1) or 1
  local list=M.clean(entries,laps,first)
  if #entries>0 and #list==0 then return end
  if #list~=#entries then return end
  local nextStop=list[1]
  if racing then
    c.stops=list;c.manual=#list>0
    c.requested=nextStop~=nil and nextStop.lap==first
    if nextStop then c.plan=nextStop end
    if not c.requested and c.phase=='APPROACH' then c.phase='TRACK' end
    c.record.schedule=list
    s.pits.uiClock=1
  else
    s.pitStops=list;s.pitPlan=nextStop;s.pitRequested=false
    s:saveIntent()
    s:broadcast()
  end
  return list
end
return M
