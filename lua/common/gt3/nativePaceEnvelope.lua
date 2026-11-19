-- Mission centerline preview supplements the native plan's shortened horizon.
-- Limits target speed before pedal planning; never rewrites steering or inputs.
local M={}
local points,curve,segments,index,active
function M.configure(nodes)
  points,curve,segments,index,active=nil,nil,nil,nil,false
  if type(nodes)~='table' or #nodes<3 then return false end
  local p={}
  for i,n in ipairs(nodes) do
    if type(n)~='table' or type(n[1])~='number' or type(n[2])~='number' or type(n[3])~='number' then return false end
    p[i]={x=n[1],y=n[2],z=n[3]}
  end
  points=p;curve={};segments={}
  for i,b in ipairs(p) do
    local a,c=p[(i-2)%#p+1],p[i%#p+1]
    local ax,ay=b.x-a.x,b.y-a.y;local bx,by=c.x-b.x,c.y-b.y
    local ab,bc,ac=math.sqrt(ax*ax+ay*ay),math.sqrt(bx*bx+by*by),math.sqrt((c.x-a.x)^2+(c.y-a.y)^2)
    curve[i]=2*math.abs(ax*by-ay*bx)/math.max(ab*bc*ac,1e-9)
    segments[i]=math.sqrt((c.x-b.x)^2+(c.y-b.y)^2+(c.z-b.z)^2)
  end
  -- Suppress isolated discretization peaks without erasing real hairpins.
  local filtered={}
  for i,k in ipairs(curve) do
    local a,b=curve[(i-2)%#curve+1],curve[i%#curve+1]
    filtered[i]=math.max(k*0.85,math.min(k,(a+2*k+b)*0.25))
  end
  curve=filtered
  return true
end
function M.limit(pos,speed,rawGrip,enabled,speedMode)
  if not points or not enabled or speedMode=='set' then active=false;return nil end
  local best,d2,fraction=nil,math.huge,0
  local function check(i)
    local p,q=points[i],points[i%#points+1]
    local dx,dy,dz=q.x-p.x,q.y-p.y,q.z-p.z
    local length2=dx*dx+dy*dy+dz*dz
    local t=length2>1e-9 and math.max(0,math.min(1,((pos.x-p.x)*dx+(pos.y-p.y)*dy+(pos.z-p.z)*dz)/length2)) or 0
    local d=(pos.x-p.x-t*dx)^2+(pos.y-p.y-t*dy)^2+(pos.z-p.z-t*dz)^2
    if d<d2 then best,d2,fraction=i,d,t end
  end
  if index then for d=-4,20 do check((index-1+d)%#points+1) end end
  if not best or d2>2500 then for i=1,#points do check(i) end end
  index=best
  -- Deliberate friction reserve; use the unscaled physical estimate rather
  -- than compounding the governor's optimistic grip multiplier.
  local grip=math.max(0.3,math.min(rawGrip or 1,2.0))
  local lateral=grip*9.80665*0.85
  local braking=grip*9.80665*0.75
  local horizon=math.min(650,math.max(250,speed*speed/(2*braking)+80))
  local nextIndex=best%#points+1
  local currentCurve=curve[best]*(1-fraction)+curve[nextIndex]*fraction
  local limit=currentCurve>1e-5 and math.sqrt(lateral/currentCurve) or math.huge
  local limiting=best
  local distance=segments[best]*(1-fraction)
  for step=1,#points-1 do
    local i=(best-1+step)%#points+1
    if distance>horizon then break end
    local v2=curve[i]>1e-5 and lateral/curve[i] or math.huge
    -- Position interpolation replaces the previous half-segment uncertainty.
    -- Keep only an explicit actuator/sampling reaction allowance.
    local candidate=math.sqrt(v2+2*braking*math.max(0,distance-speed*0.20))
    if candidate<limit then limit,limiting=candidate,i end
    distance=distance+segments[i]
  end
  -- Do not force early coasting while well below the feasible envelope.
  -- Hysteresis avoids repeatedly engaging/releasing near the same threshold.
  if active then active=speed+3>=limit else active=speed+1.5>=limit end
  return limit,limiting-1,active
end
return M
