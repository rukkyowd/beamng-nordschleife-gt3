-- Deterministic session rules shared by the garage and race director.
local M={}
local min,max,abs=math.min,math.max,math.abs
local function bound(x,a,b) return max(a,min(b,x)) end
local function integer(x,a,b,d) return math.floor(bound(tonumber(x) or d,a,b)) end
local function option(value,choices,default)
  for _,v in ipairs(choices) do if v==value then return v end end
  return default
end
function M.options(o)
  o=o or {}
  local points={}
  for n in tostring(o.points or ''):gmatch('%d+') do
    if #points<24 then points[#points+1]=tostring(integer(n,0,999,0)) end
  end
  return {format=option(o.format,{'race','series','career'},'race'),
    classes=o.classes==true,adaptive=o.adaptive==true,record=o.record~=false,
    weather=option(o.weather,{'fixed','sunny','cloudy','lightRain','rainy','stormy','cycle'},'fixed'),
    hour=integer(o.hour,0,23,14),minutes=integer(o.minutes,0,1440,0),
    rounds=integer(o.rounds,1,24,5),drops=integer(o.drops,0,integer(o.rounds,1,24,5)-1,0),
    tier=integer(o.tier,1,4,1),points=#points>0 and table.concat(points,',') or '25,18,15,12,10,8,6,4,2,1'}
end
function M.class(slot,total,mixed)
  return mixed and slot>math.ceil(total*.5) and 'Cup' or 'GT3'
end
function M.standings(season)
  local out={}
  for name,driver in pairs(season.drivers or {}) do
    local sorted={}
    for _,result in ipairs(driver.scores or {}) do sorted[#sorted+1]=result end
    table.sort(sorted,function(a,b) return a>b end)
    local total=0
    for i=1,#sorted-min(season.drops or 0,max(0,#sorted-1)) do total=total+sorted[i] end
    out[#out+1]={name=name,points=total,class=driver.class,wins=driver.wins or 0}
  end
  table.sort(out,function(a,b)
    if a.points~=b.points then return a.points>b.points end
    if a.wins~=b.wins then return a.wins>b.wins end
    return a.name<b.name
  end)
  local places={}
  for _,d in ipairs(out) do places[d.class]=(places[d.class] or 0)+1;d.rank=places[d.class] end
  return out
end
function M.score(profile,o,run,rows)
  if profile.last==run or o.format=='race' then return false end
  local season=profile.series
  if o.format=='series' then
    if not season or season.round>=season.rounds then return false end
    local pts={}
    for n in season.points:gmatch('%d+') do pts[#pts+1]=tonumber(n) end
    local played={}
    for _,v in ipairs(rows) do
      local name=v.isPlayer and 'You' or v.driverName or tostring(v.id)
      local d=season.drivers[name] or {class=v.raceClass or 'GT3',scores={},wins=0}
      season.drivers[name]=d
      for i=#d.scores+1,season.round do d.scores[i]=0 end
      d.scores[season.round+1]=v.finished and (pts[v.classPos] or 0) or 0
      if v.finished and v.classPos==1 then d.wins=d.wins+1 end
      played[name]=true
    end
    for name,d in pairs(season.drivers) do if not played[name] then d.scores[season.round+1]=0 end end
    season.round=season.round+1
  else
    local career=profile.career
    for _,v in ipairs(rows) do
      if v.isPlayer and v.finished and o.tier<=career.unlocked then
        local gain=max(1,12-(v.classPos or v.position or 12))*o.tier
        career.points=career.points+gain
        career.starts=career.starts+1
        if v.classPos==1 then career.wins=career.wins+1 end
        if v.classPos<=3 or career.points>=15*o.tier then career.unlocked=max(career.unlocked,min(4,o.tier+1)) end
      end
    end
  end
  profile.last=run
  return true
end
function M.adapt(skill,human,ai)
  if not human or not ai or human<=0 or ai<=0 then return skill end
  return bound(skill+bound((ai/human-1)*.22,-.008,.008),.965,1.015)
end
function M.levels(d)
  d=d or {}
  local impact=bound((d.impact or 0)/1200,0,.75)
  return {aero=bound(d.aero or impact*.55,0,1),engine=bound(d.engine or impact*.28,0,1),
    gearbox=bound(d.gearbox or impact*.17,0,1),suspension=bound(d.suspension or impact*.42,0,1)}
end
function M.loss(d)
  return bound(.16*d.aero+.24*d.engine+.12*d.gearbox+.22*d.suspension,0,.60)
end
function M.limits(c,off,dt)
  c.outside=off and (c.outside or 0)+dt or 0
  if not off then c.over=false end
  if c.outside>=.6 and not c.over then
    c.over=true;c.warnings=(c.warnings or 0)+1
    return c.warnings%3==0 and 5 or 0
  end
end
-- Assign fault only for a closing, straight rear impact in the same lane.
function M.fault(a,b)
  if not a or not b or a.inPit or b.inPit or a.dnf or b.dnf then return end
  if a.progress>b.progress then a,b=b,a end
  local gap=b.progress-a.progress
  if gap>=1.5 and gap<7 and b.speed>15 and a.speed-b.speed>12
    and a.side and b.side and abs(a.side-b.side)<1.05 then return a.id end
end
function M.flag(global,localYellow,blue,finished)
  if finished then return 'chequered' end
  if global=='red' or global=='fcy' then return global end
  if localYellow then return 'yellow' end
  return blue and 'blue' or 'green'
end
return M
