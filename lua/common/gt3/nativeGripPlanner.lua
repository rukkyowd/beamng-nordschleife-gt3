-- GT3 planner policy; physical estimates are not proof of maximum safe speed.
local M={}
function M.thermalAuthority(applied)
  local grip,count=math.huge,0
  for _,value in pairs(applied or {}) do
    if type(value)=='number' and value>0 and value<=2 then grip=math.min(grip,value);count=count+1 end
  end
  return count>=4 and grip or 1,count>=4
end
function M.applyTireGrip(base,applied,enabled)
  if not enabled then return base,1,false end
  local grip,available=M.thermalAuthority(applied)
  return base*grip,grip,available
end
function M.accelerationWindow(target,error,enabled,taperBand)
  local native=.25*target
  if not enabled or error<=0 or error>=native then return native end
  -- Narrow only the positive-error taper; never increase coefficient above1.
  -- v4: the old .20*target floor began rolling the throttle off 50+ km/h below
  -- target speed on every fast straight, which is where the half-throttle
  -- plateau in the lap census came from (49% partial throttle, 26% flat in
  -- run 20261118T052728Z; T13 launch 76% partial, Ex-Muehle 67%). Racing
  -- technique is to hold full throttle until the speed error is nearly
  -- closed, then trail off over the last few m/s. The band is a speed error,
  -- not a distance: returning `error` makes the coefficient exactly 1.
  local band=math.max(taperBand or .04*target,2.0)
  if error>=band then return error end
  return band
end
function M.driveSlipRestoreRate(longitudinalSlip,lateralG,bodySlipRatio,settledPower)
  -- Once the driven tyres are rolling cleanly, restore torque while the
  -- chassis has room for it. The ordinary filter owns loaded exits and cuts.
  if longitudinalSlip<=.09 and lateralG<1.3 and bodySlipRatio<.06 then
    if settledPower and longitudinalSlip<=.07 and lateralG<1.0 then return 20 end
    return 12
  end
end
function M.steeringBase(base,speed,enabled)
  -- Peregrinus applies this speed multiplier internally. Cancel only that
  -- multiplier for GT3; leave its traffic, curvature and temporal logic intact.
  if not enabled then return base end
  return base/math.max(1,math.min(speed/30,2))
end
function M.horizon(native,speed,grip,enabled)
  if not enabled then return native end
  -- Extend actual native route planning, not a separate checkpoint speed cap.
  local braking=math.max(.3,grip)*9.80665*.65
  return math.max(native,math.min(550,speed*speed/(2*braking)+speed*.5+80))
end
function M.budget(aggression,grip,enabled,paceGain)
  local native=math.min(aggression,grip)
  if not enabled or grip~=grip or grip<=0 then return native end
  -- Use the live load-dependent estimate with a reserve. First validation
  -- stage bounds demand growth to 10%; do not invent an aero/downforce model.
  local baseline=math.max(native,math.min(grip*0.98,native*1.15))
  return math.min(grip,baseline*math.max(1,math.min(paceGain or 1,1.15)))
end
function M.vertical(raw,v1,v2,enabled)
  if not enabled then return raw end
  -- x is forward distance, z is height. Rising slope is a compression;
  -- falling slope is a crest. Only the latter creates a loss-of-contact ceiling.
  return v1.x*v2.z-v1.z*v2.x < 0 and raw or 0
end
-- v3.4.4 raw crest caps: the engine's temporally smoothed curvatureZ washed the
-- Flugplatz crest out (run 20261112T034505Z: fresh 650002 load, plan targets
-- still 314/305 at the crest, GT3-NativeTrace crest=0.00000 everywhere), so
-- the smoothed-value ceiling never engaged and the car crested at 239 km/h a
-- sixth time. Compute the vertical curvature straight from the plan geometry -
-- the same 3-node slope/difference math calibrated against race.race.json in
-- crest_scan.py (node 118 kz 0.001228 -> with reserve 0.5 a ~227 km/h cap,
-- between the stable 225 crossing and the 239 crashes) - and store a squared-
-- speed cap per node. Smoothed-geometry ceilings stay in place; this only
-- ever tightens.
local function crestSpan(a,b,originalGeometry)
  if originalGeometry and a.posOrig and b.posOrig and a.posOrig.x and b.posOrig.x then
    local dx,dy,dz=b.posOrig.x-a.posOrig.x,b.posOrig.y-a.posOrig.y,b.posOrig.z-a.posOrig.z
    return math.max(1e-6,math.sqrt(dx*dx+dy*dy+dz*dz))
  end
  return math.max(a.length or 0,1e-6)
end
function M.crestCaps(plan,reserve,latAccel,zones,preferSurfaceCorners)
  if not plan or plan.planCount<3 then return end
  local r=math.max(reserve or 1,0)
  for i=2,plan.planCount-1 do
    local a,b,c=plan[i-1],plan[i],plan[i+1]
    -- Original navigation heights must use their own distances. An actual
    -- ego anchor can shorten the driven first edge almost to zero without
    -- moving posOrig; mixing these references manufactures a severe crest.
    local d1=crestSpan(a,b,plan.gt3SurfaceOriginalCrestGeometry)
    local d2=crestSpan(b,c,plan.gt3SurfaceOriginalCrestGeometry)
    local s1=(b.posOrig.z-a.posOrig.z)/d1
    local s2=(c.posOrig.z-b.posOrig.z)/d2
    b.gt3KzRaw=(s1-s2)/((d1+d2)*0.5)
  end
  for i=2,plan.planCount-1 do
    local kz=((plan[i-1].gt3KzRaw or 0)+(plan[i].gt3KzRaw or 0)+(plan[i+1].gt3KzRaw or 0))/3
    plan[i].gt3CrestCapSq=kz>1e-5 and r*9.81/kz or math.huge
  end
  -- v3.4.12 horizontal kink caps, zone-locked: raw 3-point planar curvature
  -- (Menger, peak-preserving over the 3-node raw window). The raw estimate
  -- over-reads ordinary bends (pathnode wiggle: node 40 read 145 km/h vs the
  -- engine's 285 - the full capped lap lost ~90 s to this), so horizontal
  -- caps apply ONLY inside mission-declared danger zones (world-position
  -- circles around the proven crash complexes: Flugplatz 123-132 after its
  -- crest, Kesselchen 550-557). zones=nil keeps the everywhere behavior for
  -- fixtures; each zone may carry pace (hcap scales with pace^2).
  for i=2,plan.planCount-1 do
    local a,b,c=plan[i-1],plan[i],plan[i+1]
    local d1=crestSpan(a,b,plan.gt3SurfaceOriginalCrestGeometry)
    local d2=crestSpan(b,c,plan.gt3SurfaceOriginalCrestGeometry)
    local v1x=(b.posOrig.x or 0)-(a.posOrig.x or 0);local v1y=(b.posOrig.y or 0)-(a.posOrig.y or 0)
    local v2x=(c.posOrig.x or 0)-(b.posOrig.x or 0);local v2y=(c.posOrig.y or 0)-(b.posOrig.y or 0)
    local d3=math.sqrt((v1x+v2x)*(v1x+v2x)+(v1y+v2y)*(v1y+v2y))
    b.gt3KhRaw=2*math.abs(v1x*v2y-v1y*v2x)/(d1*d2*math.max(d3,1e-6))
  end
  for i=2,plan.planCount-1 do
    local kh=math.max(plan[i-1].gt3KhRaw or 0,plan[i].gt3KhRaw or 0,plan[i+1].gt3KhRaw or 0)
    local b=plan[i]
    local surveyed=preferSurfaceCorners and b.gt3SurfaceForceActive and b.gt3SurfaceForce
      and b.gt3SurfaceCeiling and b.gt3SurfaceCeiling>0 and (b.gt3SurfaceBlend or 0)>=.999
    b.gt3SurfaceCornerBudgetUsed=surveyed or false
    -- A fully joined verified spline already supplies unsmoothed corner
    -- geometry with bank, aero and actual tyre condition. The raw navigation
    -- kink fallback must not impose a second, static-grip corner estimate.
    -- Vertical crest caps above remain mandatory in either mode.
    if kh>1e-5 and not surveyed then
      -- zone-locking: with zones declared, the horizontal cap applies ONLY
      -- inside a zone (pace from the zone); zones=nil keeps the everywhere
      -- behavior (pace 1) for fixtures and callers that want it global.
      local pace=nil
      if zones==nil then
        pace=1
      else
        local b=plan[i]
        for z=1,#zones do
          local zz=zones[z]
          local dx=(b.posOrig.x or 0)-(zz.x or 0);local dy=(b.posOrig.y or 0)-(zz.y or 0)
          local rr=zz.r or 0
          if dx*dx+dy*dy<=rr*rr then pace=zz.pace or 1 break end
        end
      end
      if pace then
        local hcap=(latAccel or 9.81)/kh*pace*pace
        if hcap<plan[i].gt3CrestCapSq then plan[i].gt3CrestCapSq=hcap end
      end
    end
  end
  -- v3.4.7 anticipatory envelope (ab raised 6 -> 10 in v3.4.12: the crest
  -- envelope was pacing the whole approach off the kink cap - crest arrival
  -- 185 vs the crest's own 211 cap; ab=10 with the crest reserve at 0.5 puts
  -- the arrival near the crest's own cap while still braking ~100 m early).
  local ab=10.0
  for i=plan.planCount-2,2,-1 do
    local cap=plan[i].gt3CrestCapSq
    local d=0
    for j=i+1,math.min(plan.planCount-1,i+6) do
      d=d+(plan[j-1].length or 0)
      if d>80 then break end
      local reach=plan[j].gt3CrestCapSq
      if reach then
        reach=reach+2*ab*d
        if reach<cap then cap=reach end
      end
    end
    plan[i].gt3CrestCapSq=cap
  end
end
function M.annotate(n,horizontalSq,verticalSq,enabled,brakingReserve)
  -- Brake planning reserves load-transfer/combined-force headroom; does not
  -- change local corner ceilings or the forward acceleration integrator.
  -- .75 made the plan brake ~25 percent earlier than the car can actually
  -- brake; .85 keeps a headroom for surface variation while braking near
  -- real capability (the coast guard paces arrival, so this is plan shape).
  n.gt3BrakeAccel=enabled and n.acc_max and n.acc_max*math.max(.75,math.min(brakingReserve or .90,.90)) or nil
  n.gt3HorizontalSpeed=math.sqrt(horizontalSq)
  n.gt3VerticalSpeed=math.sqrt(verticalSq)
  n.gt3ConstraintReason=horizontalSq<=verticalSq and 'horizontal_curvature' or 'crest'
  n.gt3ConstraintPathIndex=n.pathidx
end
return M
