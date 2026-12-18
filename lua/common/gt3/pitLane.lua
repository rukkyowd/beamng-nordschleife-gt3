-- One reference line for guidance, control and timing. Negative stations
-- approach the GP line at the end of the lap. Positive lateral is left.
local nodes=require('gt3/pitSurvey')
local M={limit=50,entry=-472,limitIn=-435,limitOut=65,merge=145,exit=208,boxSide=-5.25}
local min,max,abs,sqrt=math.min,math.max,math.abs,math.sqrt
local function clamp(x,a,b) return min(b,max(a,x)) end
function M.box(slot) return -210+12.5*(slot-1) end
-- Smooth turn-in, a straight settling zone, and a separate exit arc.
-- The path is indexed by the axle midpoint. The guide uses this path too.
local BOX_FLAT=3.6
function M.offset(s,box)
  if not box then return 0 end
  local d=s-box
  local u=clamp((math.abs(d)-BOX_FLAT)/((d<0 and 16.3 or 15.5)-BOX_FLAT),0,1)
  return M.boxSide*(1-u*u*(3-2*u))
end
function M.point(s,side)
  local f=clamp((s+635)/5,0,#nodes-1)
  local i=min(#nodes-1,math.floor(f)+1)
  local a,b=nodes[i],nodes[i+1]
  local x,y=b[1]-a[1],b[2]-a[2]
  local k=(side or 0)/sqrt(x*x+y*y)
  local u=f-i+1
  return a[1]+u*x-k*y,a[2]+u*y+k*x,a[3]+u*(b[3]-a[3])
end
function M.project(p,dir)
  -- Most of the 24h circuit is outside this rectangle.
  if p.x< -900 or p.x> -125 or p.y< -2800 or p.y> -2030 or p.z<380 then return end
  local best,s,side,heading=32*32
  for i=1,#nodes-1 do
    local a,b=nodes[i],nodes[i+1]
    local x,y=p.x-a[1],p.y-a[2]
    if abs(x)<40 and abs(y)<40 then
      local dx,dy=b[1]-a[1],b[2]-a[2]
      local q=dx*dx+dy*dy
      local t=clamp((x*dx+y*dy)/q,0,1)
      local d=(x-t*dx)^2+(y-t*dy)^2
      if d<best and abs(p.z-a[3]-t*(b[3]-a[3]))<3 then
        best,s,side=d,-635+5*(i-1+t),(dx*y-dy*x)/sqrt(q)
        heading=dir and (dir.x*dx+dir.y*dy)/sqrt(q) or 1
      end
    end
  end
  if s and s> -634 and s<254 then return s,side,heading end
end

local slick={supersoft=true,soft=true,medium=true,hard=true}
function M.plan(litres,compound,repair)
  return {litres=clamp(math.floor(tonumber(litres) or 20),0,100),
    compound=slick[compound] and compound or 'medium',repair=repair~=false}
end
function M.strategy(lap,laps,slot,stops,data,rate,neutral)
  if lap>=laps then return end
  local left=laps-lap
  local low=data.fuel and data.fuel<rate*1.22
  local worn=data.condition and data.condition<45
  local hit=(data.damage or 0)>180
  -- Spread normal stops across three laps by physical box number. Two
  -- boxes are 25 m apart, within the 27 m departure conflict area.
  local due=laps>=5 and stops==0 and lap>=2+(slot-1)%3
  if low or worn or hit or due or (neutral and stops==0 and laps>=3) then
    -- Cover variation between the garage estimate and actual stint burn.
    local reserve=left>1 and .65 or .3
    local need=max(0,math.ceil((left+reserve)*rate-(data.fuel or 0)))
    return M.plan(need,left>=3 and 'hard' or 'medium',true),
      low and 'fuel' or worn and 'wear' or hit and 'damage' or neutral and 'safety_car' or 'scheduled'
  end
end
function M.tasks(plan,data)
  local fuel=plan.litres
  if data.capacity and data.fuel then fuel=clamp(fuel,0,max(0,data.capacity-data.fuel)) end
  local damage=max(0,(data.damage or 0)-5)
  local repair=plan.repair and min(14,damage/55) or 0
  local refuel=fuel*.2
  -- Four seconds to secure and lift, ten for the set, eleven for
  -- inspection, lowering and release. Repairs can overlap refuelling.
  return {fuelL=fuel,fuelSec=refuel,tyreSec=10,compound=plan.compound,
    inspectSec=11,liftSec=4,repairSec=repair,repair=plan.repair,
    duration=25+max(refuel,repair)}
end
function M.taskAt(t,elapsed)
  if elapsed<4 then return 'Secure and lift' end
  if elapsed<14 then return 'Fit '..t.compound end
  if elapsed<14+min(t.fuelSec,t.repairSec) then return 'Fuel and repair' end
  if elapsed<14+t.fuelSec then return 'Refuelling' end
  if elapsed<14+t.repairSec then return 'Repairing' end
  return 'Inspect and lower'
end
function M.inBox(s,side,heading,box)
  return abs(s-box)<=.48 and abs(side-M.boxSide)<=.36 and heading>math.cos(math.rad(4))
end
-- Gap from another car to the conflict point. Preserve the actual measured
-- front/rear gaps, including a genuine zero, for release audits.
function M.clear(field,own,at,merge)
  local rear,front,seconds,apron
  for id,o in pairs(field) do
    if id~=own and o.s and (merge or abs(o.side)<3.7) then
      local d=o.s-at
      if d<0 then
        rear=min(rear or math.huge,-d)
        if o.speed>.5 then seconds=min(seconds or math.huge,-d/o.speed) end
      else front=min(front or math.huge,d) end
    end
  end
  local ok=not apron and (not front or front>(merge and 18 or 10)) and (not rear or rear>10)
    and (not seconds or seconds>(merge and 4 or 2.5))
  return ok,{rearM=rear,frontM=front,rearSec=seconds,apronM=apron,clear=ok}
end
-- Pure pursuit, right steering positive. Use the path ahead of the box
-- for heading even while braking to a stop.
function M.drive(p,dir,s,speed,box,stop,gap)
  local look=clamp(4+speed*.46,4,14)
  -- Look slightly past the stop point on the box's straight section so the
  -- car finishes the turn and straightens before it stops.
  local docking=box and stop==box and s>box-23
  if docking then look=clamp(1.85+speed*.22,2.2,3.4) end
  local lookS=s+look
  if stop and lookS>stop+BOX_FLAT then lookS=stop+BOX_FLAT end
  local x,y=M.point(lookS,M.offset(lookS,box))
  local dx,dy=x-p.x,y-p.y
  local steer=math.atan(7.5*(dx*dir.y-dy*dir.x)/max(4,dx*dx+dy*dy))/.48
  if docking and s>=box-5 then
    local a,b=M.point(s,M.boxSide)
    local x1,y1=M.point(s+1,M.boxSide)
    local x2,y2=M.point(s-1,M.boxSide)
    local u,v=x1-x2,y1-y2
    local len=sqrt(u*u+v*v)
    local error=((p.y-b)*u-(p.x-a)*v)/len
    local yaw=(dir.y*u-dir.x*v)/len
    local settle=clamp((s-box+2.8)/2,0,1)
    steer=(1.62-1.35*settle)*error+(3.08+3.7*settle)*yaw
  end
  local target=13.05
  if s< -515 then target=min(23,sqrt(13^2+6*(-515-s))) end
  if s>78 then target=min(23,13+(s-78)*.09) end
  if box and abs(s-box)<40 then target=min(target,6.0) end
  if docking then
    local d=stop-s
    target=min(target,4.1,sqrt(max(0,3.4*(d-.05))),max(0,(d+.06)*1.25))
  elseif stop then target=min(target,sqrt(max(0,5.2*(stop-s-1.5)))) end
  if gap then target=min(target,sqrt(max(0,5*(gap-9)))) end
  local err=target-speed
  if docking and stop-s<4 then
    return clamp(steer,-1,1),target>.15 and clamp(err*.24+.038,0,.38) or 0,clamp(-err*.52,0,1),target
  end
  return clamp(steer,-1,1),clamp(err*.19+.035,0,.56),clamp(-err*.24,0,1),target
end
return M
