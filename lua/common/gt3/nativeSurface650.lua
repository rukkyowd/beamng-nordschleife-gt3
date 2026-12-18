-- Surveyed physical corridor + load-aware native planner inputs.
-- No speed/pedal replay. Opt-in line and force modes are independent.
local M={generation=0}
-- Line samples are read for the same stations over and over: every plan row,
-- every repeated plan build and every preview that looks the same distance
-- ahead. Memoize the sample by station. Callers treat the returned table as
-- read-only; the lane-offset code copies it before it edits a row.
local sampleCache,sampleCacheCount={},0
-- Endpoint samples (t=0 and t=1) are identical for every caller at that
-- station. Cache them so the repeated projection refinement and chord reads
-- do not rebuild the spline each time. Cleared together with the sample cache
-- whenever the line or its repairs change.
local endpointCache={}
local SAMPLE_CACHE_MAX=4096
local function clearSampleCache() sampleCache,sampleCacheCount={},0;endpointCache={} end
local sqrt,abs,min,max=math.sqrt,math.abs,math.min,math.max
local G=9.80665
local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
local function cross(a,b) return {a[2]*b[3]-a[3]*b[2],a[3]*b[1]-a[1]*b[3],a[1]*b[2]-a[2]*b[1]} end
local function normalized(a)
  local length=sqrt(dot(a,a));if length<1e-12 then return {0,0,1} end
  return {a[1]/length,a[2]/length,a[3]/length}
end
local function lerp(a,b,t) return a+(b-a)*t end
local function xyz(v) return {v.x or v[1],v.y or v[2],v.z or v[3]} end
local function configKey(config) return tostring(config or ''):gsub('\\','/'):match('([^/]+)%.pc$') or config end
-- The surveyed centre jogs through the GP merge. Join the two straights
-- with one quintic per horizontal axis. Keep the surveyed elevation, road
-- edges and station coordinates. The ends match position, slope and bend.
local joinStart,joinEnd=24800,25020
local function gpLine()
  local a,b=M.sampleAtStation(joinStart),M.sampleAtStation(joinEnd)
  local h=joinEnd-joinStart
  local line={}
  for k=1,2 do
    local start,slope,bend=a.preferred[k],a.derivative[k]*h,a.secondDerivative[k]*h*h*.5
    local x=b.preferred[k]-start-slope-bend
    local v=b.derivative[k]*h-slope-2*bend
    local acc=b.secondDerivative[k]*h*h-2*bend
    line[k]={start,slope,bend,10*x-4*v+.5*acc,-15*x+7*v-acc,6*x-3*v+.5*acc}
  end
  return line
end

function M.configure(profile,model,config,context)
  M.gpLine=nil
  clearSampleCache()
  M.profile=nil;M.grid=nil;M.exitKerbApproach=nil;M.lineRepair=nil;M.rollingLineRepair=nil;M.soloLineRepair=nil;M.gripReserveActive=nil;M.generation=M.generation+1;M.error=nil;M.joinStation=nil;M.joinProgress=0;M.wasTraffic=false;M.connectionLength=nil
  M.kallenhardLineRepair=nil
  M.eiskurveLineRepair=nil
  M.eschbachLineRepair=nil
  M.hatzenbachLineRepair=nil
  M.mutkurveExitLineRepair=nil
  if not profile or profile.kind~='gt3_physical_surface' or profile.schemaVersion~=1 then M.error='schema';return false end
  if model~=profile.vehicleModel or configKey(config)~=profile.vehicleConfig then M.error='vehicle_configuration';return false end
  if not context or not context.mapVerified or context.level~=profile.level then M.error='unverified_map';return false end
  if not profile.sourceHashes or not context.sourceHash or context.sourceHash~=profile.sourceHashes['line_candidate.json'] then M.error='model_verification_hash_mismatch';return false end
  if not context.widthM or not context.lengthM or abs(context.widthM-profile.vehicle.widthM)>.05 or abs(context.lengthM-profile.vehicle.lengthM)>.05 then M.error='vehicle_dimensions';return false end
  local validation=profile.validation
  if not profile.stations or #profile.stations<10 or not validation then M.error='geometry_validation';return false end
  local archived=profile.restoredBaseline and profile.restoredBaseline.id=='650_20261110' and validation.restoredBaseline
  local surveyed=profile.lineReference=='front' and profile.chassisOrientation=='rear_axle_kinematic'
    and validation.footprintViolations==0 and validation.wallFootprintViolations==0
    and type(validation.denseStepM)=='number' and validation.denseStepM>0 and validation.denseStepM<=.5
    and type(validation.footprintSamples)=='number' and type(profile.lineLengthM)=='number'
    and profile.lineLengthM>0 and validation.footprintSamples*validation.denseStepM>=profile.lineLengthM
  if not archived and not surveyed then M.error='geometry_validation';return false end
  if not profile.downforceCoefficient or profile.downforceCoefficient<0 or profile.downforceCoefficient>.01 then M.error='load_coefficient';return false end
  local grid,exitKerbApproach={},{};local size=40
  local kerbStep=validation.exitKerbDenseStepM
  local kerbVerified=surveyed and type(kerbStep)=='number' and kerbStep>0 and kerbStep<=.5
    and type(profile.sourceHashes['exit_kerb_dense_screen.json'])=='string'
  for i,a in ipairs(profile.stations) do
    local b=profile.stations[i%#profile.stations+1]
    if not a.preferredDerivative or a.low>a.high then M.error='station';return false end
    if a.exitKerbLeftM or a.exitKerbRightM then
      local left,right=a.exitKerbLeftM or 0,a.exitKerbRightM or 0
      -- BeamNG's JSON decoder can round a written 0.7 upward by one ULP.
      if not kerbVerified or a.junction or type(left)~='number' or type(right)~='number'
        or not (left>=0 and left<=.700001 and right>=0 and right<=.700001) then M.error='exit_kerb_geometry';return false end
      a.exitKerbLeftM,a.exitKerbRightM=min(left,.7),min(right,.7)
      if left>0 or right>0 then
        for offset=-2,#profile.stations-3 do
          local index=(i-1-offset)%#profile.stations+1
          if offset>0 and (a.s-profile.stations[index].s)%profile.lengthM>65 then break end
          exitKerbApproach[index]=true
        end
      end
    end
    for x=math.floor(min(a.center[1],b.center[1])/size),math.floor(max(a.center[1],b.center[1])/size) do
      for y=math.floor(min(a.center[2],b.center[2])/size),math.floor(max(a.center[2],b.center[2])/size) do
        local key=x..':'..y;grid[key]=grid[key] or {};grid[key][#grid[key]+1]=i
      end
    end
  end
  M.profile=profile;M.grid=grid;M.exitKerbApproach=exitKerbApproach
  if surveyed and context.sourceHash=='d2360d763b0be2c0804e6b4118d083ec5c65e848b73d6fe2cbe739eb8d5bc325' then
    M.gpLine=gpLine()
  end
  return true
end
function M.load(path,model,config,context)
  return M.configure(jsonReadFile(path),model,config,context)
end
function M.activeLine(parameters) return M.profile~=nil and parameters.gt3RaceEnabled and parameters.gt3SurfaceLineEnabled==true end
function M.activeForce(parameters) return M.profile~=nil and parameters.gt3RaceEnabled and parameters.gt3SurfaceForceEnabled==true end
local function matchedRepair(repair)
  if repair and repair.baseLineSha256==M.profile.sourceHashes['line_candidate.json'] then return repair end
end
function M.selectLineRepair(parameters,standalone)
  local selected,rolling,solo,kallenhard,eiskurve,eschbach,hatzenbach,mutkurveExit
  if M.activeLine(parameters) then
    if parameters.gt3OpeningLineRepairEnabled==true then
      selected=matchedRepair(M.profile.lineClearanceRepair)
      rolling=matchedRepair(M.profile.rollingLineClearanceRepair)
    end
    if standalone then
      solo=matchedRepair(M.profile.soloFinalLineRepair)
      if parameters.gt3KallenhardExitLineEnabled==true then
        kallenhard=matchedRepair(M.profile.soloKallenhardLineRepair)
      end
      if parameters.gt3EiskurveLineEnabled==true then
        eiskurve=matchedRepair(M.profile.soloEiskurveLineRepair)
      end
      if parameters.gt3EschbachLineEnabled==true then
        eschbach=matchedRepair(M.profile.soloEschbachLineRepair)
      end
      if parameters.gt3HatzenbachLineEnabled==true then
        hatzenbach=matchedRepair(M.profile.soloHatzenbachLineRepair)
      end
      if parameters.gt3MutkurveExitLineEnabled==true then
        mutkurveExit=matchedRepair(M.profile.soloMutkurveExitLineRepair)
      end
    end
  end
  if selected~=M.lineRepair or rolling~=M.rollingLineRepair or solo~=M.soloLineRepair
    or kallenhard~=M.kallenhardLineRepair or eiskurve~=M.eiskurveLineRepair
    or eschbach~=M.eschbachLineRepair or hatzenbach~=M.hatzenbachLineRepair
    or mutkurveExit~=M.mutkurveExitLineRepair then
    M.lineRepair=selected;M.rollingLineRepair=rolling;M.soloLineRepair=solo
    M.kallenhardLineRepair=kallenhard;M.eiskurveLineRepair=eiskurve;M.eschbachLineRepair=eschbach
    M.hatzenbachLineRepair=hatzenbach
    M.mutkurveExitLineRepair=mutkurveExit
    M.generation=M.generation+1
    clearSampleCache()
  end
end
function M.repairOffset(s,repair)
  repair=repair or M.lineRepair
  if not repair then return 0,0,0 end
  local distance=(s-repair.centerM+M.profile.lengthM*.5)%M.profile.lengthM-M.profile.lengthM*.5
  local u=distance/repair.halfLengthM
  if abs(u)>=1 then return 0,0,0 end
  local q=1-u*u
  -- Compact C2 displacement: position, tangent and curvature all meet the
  -- archived trajectory exactly at the ends of this local repair.
  return q*q*q,-6*u*q*q/repair.halfLengthM,(-6+36*u*u-30*u^4)/repair.halfLengthM^2
end
local function applyLineRepair(s,repair,p,d1,d2)
  if not repair then return end
  local w,dw,ddw=M.repairOffset(s,repair)
  if w==0 then return end
  for k=1,3 do
    local offset=repair.offsetXYZ[k]
    p[k]=p[k]+offset*w;d1[k]=d1[k]+offset*dw;d2[k]=d2[k]+offset*ddw
  end
end
-- ADVAN-Bogen, local cubic B-spline in the surveyed bend's cross-track
-- direction. Zero control points outside the window give C2 joins. Retain
-- the actual boundaries for footprint checks, traffic and overtaking.
local advan={0.104,0.238,0.424,0.768,1.249,1.540,1.324,0.370,-1.345,-2.732,-3.105,
  -2.633,-1.273,0.413,1.370,1.481,1.353,1.264,0.942,0.271,-0.160}
local advanAxis={-.530,.847,.040}
local function advanLine(station,p,d1,d2)
  local u=(station-3080)/20
  local i=math.floor(u)
  local t=u-i
  local a,b,c,d=advan[i] or 0,advan[i+1] or 0,advan[i+2] or 0,advan[i+3] or 0
  local x,y,z=3*(c-a),3*(a-2*b+c),d-a+3*(b-c)
  local w=(a+4*b+c+t*(x+t*(y+t*z)))/6
  local slope=(x+t*(2*y+3*t*z))/120
  local bend=(2*y+6*t*z)/2400
  for k=1,3 do
    local n=advanAxis[k]
    p[k],d1[k],d2[k]=p[k]+n*w,d1[k]+n*slope,d2[k]+n*bend
  end
end
function M.sample(index,t)
  local model=M.profile;local a=model.stations[index];local b=model.stations[index%#model.stations+1]
  local ds=b.s-a.s;if ds<=0 then ds=ds+model.lengthM end
  local p,d1,d2,center,up,left={},{},{},{},{},{}
  local t2,t3=t*t,t*t*t
  for k=1,3 do
    p[k]=(2*t3-3*t2+1)*a.preferred[k]+(t3-2*t2+t)*ds*a.preferredDerivative[k]
       +(-2*t3+3*t2)*b.preferred[k]+(t3-t2)*ds*b.preferredDerivative[k]
    d1[k]=((6*t2-6*t)*a.preferred[k]+(-6*t2+6*t)*b.preferred[k])/ds
       +(3*t2-4*t+1)*a.preferredDerivative[k]+(3*t2-2*t)*b.preferredDerivative[k]
    d2[k]=((12*t-6)*a.preferred[k]+(-12*t+6)*b.preferred[k])/(ds*ds)
       +(6*t-4)*a.preferredDerivative[k]/ds+(6*t-2)*b.preferredDerivative[k]/ds
    center[k]=lerp(a.center[k],b.center[k],t);up[k]=lerp(a.up[k],b.up[k],t);left[k]=lerp(a.left[k],b.left[k],t)
  end
  local station=a.s+t*ds
  if M.gpLine and station>joinStart and station<joinEnd then
    local h=joinEnd-joinStart
    local u=(station-joinStart)/h
    for k=1,2 do
      local q=M.gpLine[k]
      local c,d,e,f=q[3],q[4],q[5],q[6]
      p[k]=q[1]+u*(q[2]+u*(c+u*(d+u*(e+u*f))))
      d1[k]=(q[2]+u*(2*c+u*(3*d+u*(4*e+u*5*f))))/h
      d2[k]=(2*c+u*(6*d+u*(12*e+u*20*f)))/(h*h)
    end
  end
  if M.gpLine and station>3040 and station<3520 then advanLine(station,p,d1,d2) end
  applyLineRepair(station,M.lineRepair,p,d1,d2)
  applyLineRepair(station,M.rollingLineRepair,p,d1,d2)
  applyLineRepair(station,M.soloLineRepair,p,d1,d2)
  applyLineRepair(station,M.kallenhardLineRepair,p,d1,d2)
  if M.eiskurveLineRepair then applyLineRepair(station,M.eiskurveLineRepair,p,d1,d2) end
  if M.eschbachLineRepair then applyLineRepair(station,M.eschbachLineRepair,p,d1,d2) end
  if M.hatzenbachLineRepair then applyLineRepair(station,M.hatzenbachLineRepair,p,d1,d2) end
  if M.mutkurveExitLineRepair then applyLineRepair(station,M.mutkurveExitLineRepair,p,d1,d2) end
  local tangent=normalized(d1);up=normalized(up);left=normalized(left)
  local lateral=normalized(cross(up,tangent));local curvature={};local tangential=dot(tangent,d2);local speedSq=dot(d1,d1)
  for k=1,3 do curvature[k]=(d2[k]-tangent[k]*tangential)/max(1e-12,speedSq) end
  return {s=(a.s+t*ds)%model.lengthM,center=center,left=left,up=up,preferred=p,tangent=tangent,
    derivative=d1,secondDerivative=d2,
    parameterSpeed=sqrt(speedSq),lateral=lateral,curvature=curvature,kL=dot(curvature,lateral),kN=dot(curvature,up),
    low=lerp(a.low,b.low,t),high=lerp(a.high,b.high,t),roadLow=lerp(a.roadLow,b.roadLow,t),roadHigh=lerp(a.roadHigh,b.roadHigh,t),
    exitKerbLeftM=lerp(a.exitKerbLeftM or 0,b.exitKerbLeftM or 0,t),
    exitKerbRightM=lerp(a.exitKerbRightM or 0,b.exitKerbRightM or 0,t),
    junction=a.junction or b.junction,index=index,fraction=t}
end
function M.project(position,hint)
  if not M.profile then return nil end
  local p=xyz(position);local x,y=math.floor(p[1]/40),math.floor(p[2]/40)
  local best,bestDistance,index,fraction
  local length=M.profile.lengthM
  for dx=-1,1 do for dy=-1,1 do
    for _,i in ipairs(M.grid[(x+dx)..':'..(y+dy)] or {}) do
      local first=M.profile.stations[i];local last=M.profile.stations[i%#M.profile.stations+1]
      local a,b=first.center,last.center
      local vx,vy,vz=b[1]-a[1],b[2]-a[2],b[3]-a[3]
      local segmentSq=max(1e-12,vx*vx+vy*vy+vz*vz)
      local t=max(0,min(1,((p[1]-a[1])*vx+(p[2]-a[2])*vy+(p[3]-a[3])*vz)/segmentSq))
      local height=p[3]-a[3]-t*vz
      local d=(p[1]-a[1]-t*vx)^2+(p[2]-a[2]-t*vy)^2+height^2
      local score=d
      if hint then
        if d>144 or abs(height)>2 then
          score=nil
        else
          if hint.direction then
            local h=hint.direction
            local alignment=(vx*h.x+vy*h.y+vz*h.z)/sqrt(segmentSq)
            score=score+20*max(0,1-alignment)
          end
          if hint.station then
            local station=first.s+t*((last.s-first.s)%length)
            local error=abs((station-hint.station+length*.5)%length-length*.5)
            score=score+min(30,error*.9)
          end
        end
      end
      if score and (not best or score<best) then best,bestDistance,index,fraction=score,d,i,t end
    end
  end end
  if not bestDistance or bestDistance>144 then return nil end
  local result=M.sample(index,fraction);result.distanceM=sqrt(bestDistance)
  if abs(p[3]-result.center[3])>2 then return nil end
  return result
end
local function sampleCachedEndpoint(index,t)
  if t==0 or t==1 then
    local key=index*2+(t==1 and 1 or 0)
    local cached=endpointCache[key]
    if not cached then cached=M.sample(index,t);endpointCache[key]=cached end
    return cached
  end
  return M.sample(index,t)
end
function M.projectPreferred(position)
  -- The battle layer and the planner project the same ego position in one
  -- step. Return the refined sample already computed for that exact position
  -- so the spline refinement runs once, not twice.
  local px,py,pz=position.x,position.y,position.z
  if px==nil then px=position[1] end
  if py==nil then py=position[2] end
  if pz==nil then pz=position[3] end
  local memo=M.projectedPreferred
  if memo and memo.generation==M.generation and memo.x==px and memo.y==py and memo.z==pz then
    return memo.result or nil
  end
  local seed=M.project(position)
  if not seed then
    M.projectedPreferred={generation=M.generation,x=px,y=py,z=pz}
    return nil
  end
  if not seed.index or not M.profile or not M.profile.stations then return seed end
  local p=xyz(position);local best,bestDistance
  -- Refine only the local route neighborhood chosen by the surveyed road.
  -- Projecting the vehicle onto the road center and then sampling an offset
  -- spline at that phase can manufacture an along-track connection error.
  for shift=-2,2 do
    local index=(seed.index-1+shift)%#M.profile.stations+1
    local a=sampleCachedEndpoint(index,0);local b=sampleCachedEndpoint(index,1)
    local chord={};local delta={}
    for k=1,3 do chord[k]=b.preferred[k]-a.preferred[k];delta[k]=p[k]-a.preferred[k] end
    local t=max(0,min(1,dot(delta,chord)/max(1e-12,dot(chord,chord))))
    local ds=M.profile.stations[index%#M.profile.stations+1].s-M.profile.stations[index].s
    if ds<=0 then ds=ds+M.profile.lengthM end
    for _=1,5 do
      local sample=sampleCachedEndpoint(index,t);local error={}
      for k=1,3 do error[k]=sample.preferred[k]-p[k] end
      local denominator=dot(sample.derivative,sample.derivative)+dot(error,sample.secondDerivative)
      if denominator<=1e-10 then break end
      local nextT=max(0,min(1,t-dot(error,sample.derivative)/denominator/ds))
      if abs(nextT-t)<1e-8 then t=nextT;break end
      t=nextT
    end
    local sample=M.sample(index,t);local error={}
    for k=1,3 do error[k]=sample.preferred[k]-p[k] end
    local distance=dot(error,error)
    if not bestDistance or distance<bestDistance then best,bestDistance=sample,distance end
  end
  best.distanceM=sqrt(bestDistance)
  M.projectedPreferred={generation=M.generation,x=px,y=py,z=pz,result=best}
  return best
end
-- Quintic lateral connection: preserve initial offset and heading, then
-- meet the reference with zero offset, slope and second derivative.
-- Ported verbatim from the archived provider that ran the validated
-- line-only opening checks (20261110T161751Z cleared Nordkehre + Hatzenbach).
function M.connectionOffset(distance,length,offset,slope)
  local t=max(0,min(1,distance/max(.1,length)))
  local t2,t3=t*t,t*t*t;local t4,t5=t3*t,t3*t*t
  return offset*(1-10*t3+15*t4-6*t5)+length*slope*(t-6*t3+8*t4-3*t5)
end
function M.sampleAtStation(station)
  station=station%M.profile.lengthM
  local cached=sampleCache[station]
  if cached then return cached end
  local rows=M.profile.stations
  local lo,hi=1,#rows
  while lo<hi do local mid=math.floor((lo+hi+1)/2);if rows[mid].s<=station then lo=mid else hi=mid-1 end end
  local nextS=rows[lo%#rows+1].s;if nextS<=rows[lo].s then nextS=nextS+M.profile.lengthM end
  local sample=M.sample(lo,(station-rows[lo].s)/(nextS-rows[lo].s))
  if sampleCacheCount>=SAMPLE_CACHE_MAX then sampleCache,sampleCacheCount={},0 end
  sampleCache[station]=sample
  sampleCacheCount=sampleCacheCount+1
  return sample
end
function M.connectionBounds(sample,length,distance,recovery,exitKerbs)
  local low,high=sample.low,sample.high
  if exitKerbs and not sample.junction and distance and distance>=0 and distance<length then
    low=low-(sample.exitKerbRightM or 0)
    high=high+(sample.exitKerbLeftM or 0)
  end
  if recovery and distance and distance>=0 and distance<length then
    local weight=M.connectionOffset(distance,length,1,0)
    local lowAllowance,highAllowance=recovery.lowAllowanceM or 0,recovery.highAllowanceM or 0
    if recovery.deltaXY then
      local preferred=(sample.preferred[1]-sample.center[1])*sample.left[1]+(sample.preferred[2]-sample.center[2])*sample.left[2]
      local displacement=recovery.deltaXY[1]*sample.left[1]+recovery.deltaXY[2]*sample.left[2]
      -- Survey sections interpolate in their own changing frame. Transport
      -- the observed displacement, not a fixed scalar excess from another
      -- section; otherwise centimetres of interpolation variation re-create
      -- a near-zero-distance snap. Never relax an initially compliant side.
      if lowAllowance>0 then lowAllowance=max(0,sample.low-preferred-displacement) end
      if highAllowance>0 then highAllowance=max(0,preferred+displacement-sample.high) end
    end
    low=low-lowAllowance*weight
    high=high+highAllowance*weight
  end
  return low,high
end
function M.connectionPoint(anchor,delta,derivative,length,distance,recovery,exitKerbs)
  local s=M.sampleAtStation(anchor.s+distance)
  local x=s.preferred[1]+M.connectionOffset(distance,length,delta[1],derivative[1])
  local y=s.preferred[2]+M.connectionOffset(distance,length,delta[2],derivative[2])
  local offset=(x-s.center[1])*s.left[1]+(y-s.center[2])*s.left[2]
  local preferred=(s.preferred[1]-s.center[1])*s.left[1]+(s.preferred[2]-s.center[2])*s.left[2]
  local z=s.preferred[3]-(offset-preferred)*dot(s.up,s.left)/max(.1,s.up[3])
  local low,high=M.connectionBounds(s,length,distance,recovery,exitKerbs)
  return {x,y,z},s,min(offset-low,high-offset)
end
-- Use a distance stencil on the selected curve, instead of differentiating
-- sparse native waypoints whose spacing changes when the plan is pruned.
function M.connectionGeometry(connection,distance)
  local step=.5
  local center=max(step,distance)
  local function point(at)
    if at>=connection.length then
      local row=M.sampleAtStation(connection.anchor.s+at)
      return row.preferred,row
    end
    return M.connectionPoint(connection.anchor,connection.delta,connection.derivative,connection.length,at)
  end
  local a,sa=point(center-step)
  local b,sb=point(center)
  local c,sc=point(center+step)
  if sa.junction or sb.junction or sc.junction then return nil end
  local ab,bc={},{}
  for k=1,3 do ab[k]=b[k]-a[k];bc[k]=c[k]-b[k] end
  local la,lb=sqrt(dot(ab,ab)),sqrt(dot(bc,bc))
  if la<.1 or lb<.1 then return nil end
  local tangent=normalized({c[1]-a[1],c[2]-a[2],c[3]-a[3]})
  local lateral=normalized(cross(sb.up,tangent))
  local curvature={}
  for k=1,3 do curvature[k]=2*(bc[k]/lb-ab[k]/la)/(la+lb) end
  return {kL=dot(curvature,lateral),kN=dot(curvature,sb.up),up=sb.up,lateral=lateral,tangent=tangent,s=sb.s}
end

function M.frontBodyFrame(tangent,up,lateralCurvature,frontToRearAxle)
  up=normalized(up)
  local parallel=dot(tangent,up);local direction={}
  for k=1,3 do direction[k]=tangent[k]-parallel*up[k] end
  direction=normalized(direction);local left=cross(up,direction)
  local beta=math.asin(max(-.99,min(.99,frontToRearAxle*lateralCurvature)))
  local body={}
  for k=1,3 do body[k]=direction[k]*math.cos(beta)-left[k]*math.sin(beta) end
  return body,normalized(cross(body,up))
end
-- The native smoothed reference velocity is near the vehicle origin, whereas
-- the surveyed trajectory and plan anchor use the front reference. Apply the
-- measured yaw contribution at that actual offset; do not mistake chassis
-- heading for the direction of travel of a point ahead of the rear axle.
function M.frontReferenceVelocity(velocity,up,yawRate,frontOffset)
  local v,u,r=xyz(velocity),xyz(up),xyz(frontOffset)
  local rotation=cross(u,r)
  return {v[1]+rotation[1]*yawRate,v[2]+rotation[2]*yawRate,v[3]+rotation[3]*yawRate}
end
function M.connectionDirection(ego,parameters)
  local direction=xyz(ego.dirVec)
  local velocity=parameters.gt3FrontVelocityConnectionEnabled and ego.gt3FrontVelocity
  if velocity then
    velocity=xyz(velocity)
    if dot(velocity,velocity)>9 and dot(velocity,direction)>0 then return normalized(velocity),true end
  end
  return direction,false
end
-- Native ego.pos is the front reference. Sample the four body corners at
-- their own stations; a center-only width subtraction misses yaw and bends.
-- This is an estimated rectangle against surveyed cross-sections, not a
-- collision query or a continuous swept-volume guarantee.
function M.footprint(front,direction,right,width,length,exitKerbs,constrainJunction)
  local p,d,r=xyz(front),xyz(direction),xyz(right)
  local result={minClearanceL=math.huge,minClearanceR=math.huge,corners={},complete=true}
  for _,rear in ipairs({0,1}) do for _,side in ipairs({-1,1}) do
    local point={}
    for k=1,3 do point[k]=p[k]-d[k]*length*rear+r[k]*width*.5*side end
    local s=M.project(point)
    if s then
      local offset=(point[1]-s.center[1])*s.left[1]+(point[2]-s.center[2])*s.left[2]
      local low,high=s.roadLow,s.roadHigh
      if constrainJunction and s.junction then
        -- The line builder includes half a car and a 0.5 m tracking
        -- reserve in these centre bounds. Keep the body inside that lane.
        local margin=width*.5+.5
        low,high=max(low,s.low-margin),min(high,s.high+margin)
      end
      local l,h=high-offset,offset-low
      if exitKerbs and not s.junction then
        local extraL,extraR=s.exitKerbLeftM or 0,s.exitKerbRightM or 0
        result.usesExitKerb=result.usesExitKerb or (l<.05 and extraL>0) or (h<.05 and extraR>0)
        l,h=l+extraL,h+extraR
      end
      result.minClearanceL=min(result.minClearanceL,l);result.minClearanceR=min(result.minClearanceR,h)
      result.corners[#result.corners+1]={posXYZ=point,stationM=s.s,clearanceL=l,clearanceR=h}
    else result.complete=false end
  end end
  if not result.complete then result.minClearanceL=nil;result.minClearanceR=nil end
  return result
end
-- Carry the heading error relative to the road at the car into the road
-- frame at the join's anchor. The anchor can be a full plan segment away.
function M.transportDirection(direction,current,anchor,weight)
  local forward,lateral=dot(direction,current.tangent),dot(direction,current.lateral)
  if forward<=.7 then return nil end
  local rotated={}
  for i=1,3 do rotated[i]=lerp(direction[i],anchor.tangent[i]*forward+anchor.lateral[i]*lateral,weight) end
  return normalized(rotated)
end

function M.selectConnection(anchor,delta,derivative,preferredLength,previousLength,forceContext,recovery,preferSmooth,exitKerbs)
  local best,previous,smoothest
  local smoothMargin,smoothImprovement=.35,.003
  preferSmooth=preferSmooth and not forceContext
  local constrainJunction=preferSmooth and anchor.junction
  local measureSmoothness=preferSmooth or anchor.junction
  local lengths={preferredLength,preferredLength*.75,preferredLength*1.3,preferredLength*.5,preferredLength*1.7}
  -- Recheck the previous curve against the current swept body before
  -- searching several alternative lengths. A well-clear current join stays
  -- stable while the speed-scaled length remains appropriate.
  local maxLength=forceContext and max(60,min(160,sqrt(forceContext.speedSq)*2)) or 60
  local evaluated={}
  local function evaluate(length)
    length=max(6,min(maxLength,length))
    if evaluated[length] then return end
    evaluated[length]=true
    local clearance,strictClearance=math.huge,math.huge;local checks=math.ceil(length)
    local usesExitKerb=false
    local peakUtilization,peakAddedCurvature=0,0;local minNormal=math.huge
    for i=0,checks do
      local distance=length*i/checks
      local p,s,reserve=M.connectionPoint(anchor,delta,derivative,length,distance,recovery,exitKerbs)
      local d0=max(0,distance-.1)
      local before=M.connectionPoint(anchor,delta,derivative,length,d0)
      local middle=M.connectionPoint(anchor,delta,derivative,length,d0+.1)
      local after=M.connectionPoint(anchor,delta,derivative,length,d0+.2)
      local v1,v2={},{}
      for k=1,3 do v1[k]=middle[k]-before[k];v2[k]=after[k]-middle[k] end
      local l1,l2=sqrt(dot(v1,v1)),sqrt(dot(v2,v2))
      local direction=normalized({after[1]-before[1],after[2]-before[2],after[3]-before[3]})
      local vector={0,0,0}
      if l1>.001 and l2>.001 then for k=1,3 do vector[k]=2*(v2[k]/l2-v1[k]/l1)/(l1+l2) end end
      local lateral=normalized(cross(s.up,direction))
      if forceContext then
        local data={kL=dot(vector,lateral),kN=dot(vector,s.up),up=s.up,lateral=lateral,
          conditionScale=forceContext.conditionScale,frictionMult=forceContext.frictionMult,
          gripReserve=forceContext.gripReserve}
        local _,normal,demand,mu=M.forceBudget(forceContext.speedSq,data)
        minNormal=min(minNormal,normal/G)
        local forceRatio=abs(demand)/max(.01,mu*max(0,normal))
        local loadRatio=(M.profile.minimumNormalLoadG or 0)*G/max(.01,normal)
        peakUtilization=max(peakUtilization,forceRatio,loadRatio)
      end
      local lateralCurvature=dot(vector,lateral)
      if measureSmoothness then
        peakAddedCurvature=max(peakAddedCurvature,abs(lateralCurvature)-abs(s.kL))
      end
      local calibration=M.profile.steeringCalibration
      local lever=M.profile.frontReferenceToRearAxleM or (calibration and calibration.frontReferenceToRearAxleM) or 0
      local right;direction,right=M.frontBodyFrame(direction,s.up,lateralCurvature,lever)
      local footprint=M.footprint(p,direction,right,M.profile.vehicle.widthM,M.profile.vehicle.lengthM,exitKerbs,constrainJunction)
      local body=footprint.complete and min(footprint.minClearanceL,footprint.minClearanceR) or -math.huge
      local offset=(p[1]-s.center[1])*s.left[1]+(p[2]-s.center[2])*s.left[2]
      local low,high=M.connectionBounds(s,length,distance,nil,exitKerbs)
      usesExitKerb=usesExitKerb or footprint.usesExitKerb or (exitKerbs
        and ((offset<s.low and low<s.low) or (offset>s.high and high>s.high)))
      strictClearance=min(strictClearance,offset-low,high-offset,body-.05)
      local bodyAllowance=recovery and (recovery.bodyAllowanceM or 0)*M.connectionOffset(distance,length,1,0) or 0
      clearance=min(clearance,reserve,body-.05+bodyAllowance)
    end
    local candidate={length=length,minimumClearance=clearance,feasible=clearance>=0,samplingStepM=length/checks,
      forceChecked=forceContext~=nil,
      usesExitKerb=usesExitKerb or false,
      strictFeasible=strictClearance>=0,minimumStrictClearance=strictClearance,
      peakForceUtilization=forceContext and peakUtilization or nil,minimumNormalLoadG=forceContext and minNormal or nil,
      peakAddedCurvature=measureSmoothness and peakAddedCurvature or nil}
    if forceContext then candidate.forceFeasible=peakUtilization<=1 end
    local better=not best
    if best then
      if candidate.feasible~=best.feasible then better=candidate.feasible
      elseif forceContext and candidate.feasible and candidate.forceFeasible~=best.forceFeasible then better=candidate.forceFeasible
      elseif forceContext and candidate.feasible and not candidate.forceFeasible then
        better=candidate.peakForceUtilization<best.peakForceUtilization
      else better=clearance>best.minimumClearance end
    end
    if better then best=candidate end
    if preferSmooth and strictClearance>=smoothMargin
      and (not smoothest or peakAddedCurvature<smoothest.peakAddedCurvature) then
      smoothest=candidate
    end
    if previousLength and length==max(6,min(maxLength,previousLength)) then previous=candidate end
  end
  if previousLength and previousLength>=preferredLength*.5 then
    evaluate(previousLength)
    if previous and previous.strictFeasible and previous.minimumStrictClearance>=smoothMargin
      and previous.length>=preferredLength*.75 and previous.length<=preferredLength*1.3
      and (not forceContext or previous.forceFeasible)
      and (not preferSmooth or previous.peakAddedCurvature<=smoothImprovement) then
      return previous
    end
  end
  for _,length in ipairs(lengths) do evaluate(length) end
  -- Longer candidates are needed only when the existing set cannot carry
  -- current speed inside both the road and actual tyre/load budgets.
  if forceContext and not (best and best.feasible and best.forceFeasible) then
    evaluate(max(preferredLength*2,sqrt(forceContext.speedSq)*1.25))
    evaluate(max(preferredLength*3,sqrt(forceContext.speedSq)*2))
  end
  local chosen=best
  -- With usable clearance on both curves, avoid creating cornering demand
  -- in the join that the surveyed line does not require.
  local smoother=smoothest and best.peakAddedCurvature-smoothest.peakAddedCurvature>smoothImprovement
  if smoother then chosen=smoothest end
  if previous and previous.feasible and chosen and chosen.feasible
      and (not forceContext or (previous.forceFeasible and chosen.forceFeasible))
      and chosen.minimumClearance-previous.minimumClearance<0.25
      and (not preferSmooth or chosen.minimumStrictClearance<smoothMargin
        or (previous.minimumStrictClearance>=smoothMargin
        and previous.peakAddedCurvature-chosen.peakAddedCurvature<=smoothImprovement)) then chosen=previous end
  return chosen
end
-- Line tracking with a quintic near-field connection and surveyed-corridor
-- clipping. Direct spline snapping alone produced abrupt heading changes at
-- the first moving anchor; this is the archived line behavior that passed
-- both opening-section crash locations in line-only testing.
function M.applyLine(plan,ego,parameters)
  plan.gt3SurfaceLineChanges=0;plan.gt3SurfaceMode=M.profile and 'shadow' or 'unavailable'
  plan.gt3SurfaceOriginalCrestGeometry=false;plan.gt3SurfaceConnectionEgoAnchored=false
  plan.gt3SurfaceConnectionUsesFrontVelocity=false
  plan.gt3SurfaceConnectionForceChecked=false;plan.gt3SurfaceConnectionForceFeasible=nil
  plan.gt3SurfaceConnectionForceUtilization=nil
  plan.gt3SurfaceConnectionPeakAddedCurvature=nil
  plan.gt3SurfaceConnectionUsesExitKerb=false
  plan.gt3SurfaceConnectionHeadingTransport=false
  plan.gt3SurfaceJunctionJoinSmoothed=false
  plan.gt3SoloForceConnection=nil
  plan.gt3SurfaceConnectionRecoveryFeasible=nil;plan.gt3SurfaceConnectionMarginRecoveryM=0
  if not M.profile then return 0 end
  M.selectLineRepair(parameters)
  if not parameters.gt3RaceEnabled then return 0 end
  local apply=M.activeLine(parameters);local changes=0
  -- Raw navigation heights and curvature need raw navigation distances even
  -- with the normal archived anchor: the surveyed line changes edge lengths
  -- during joins and corner placement too. Mixing references invents crests.
  plan.gt3SurfaceOriginalCrestGeometry=apply
  local tacticalLatOffset = plan.gt3DefenseTarget or plan.gt3AttackTarget
  local tacticalActive = tacticalLatOffset~=nil
  local traffic=(not tacticalActive) and (plan.gt3TrafficManeuver or (plan.offset and abs(plan.offset)>.05) or (plan.trafficMinProjSpeed and plan.trafficMinProjSpeed<ego.speed))
  plan.gt3BaselineTraffic=traffic
  -- Main/left/right plans are evaluated in the same frame. Their joins must
  -- be independent: an offset alternative must not reset the main line join.
  local state=plan.gt3SurfaceLineState
  if not state or state.generation~=M.generation then
    state={generation=M.generation,joinProgress=0,wasTraffic=false}
    plan.gt3SurfaceLineState=state
  end
  local current=M.projectPreferred(ego.pos or plan[1].pos)
  -- This state belongs only to this plan. Reset on its own traffic entry so
  -- the eventual return cannot snap straight back to a fully joined line.
  if not apply or (traffic and not state.wasTraffic) then
    state.joinStation=nil;state.joinProgress=0
  end
  -- A fixed30m rejoin takes under a second at race speed and can throw the
  -- car across the road immediately after a defensive move. Preserve at
  -- least two seconds of travel for the default moving merge.
  local joinLength=max(0,parameters.gt3SurfaceLineJoinM or max(30,(ego.speed or 0)*2))
  if current and apply and not traffic then
    if state.joinStation then
      local delta=(current.s-state.joinStation+M.profile.lengthM*.5)%M.profile.lengthM-M.profile.lengthM*.5
      state.joinProgress=min(joinLength,max(0,(state.joinProgress or 0)+delta))
    end
    state.joinStation=current.s
  end
  state.wasTraffic=traffic
  local fraction=joinLength>0 and min(1,(state.joinProgress or 0)/joinLength) or 1
  local joinWeight=fraction*fraction*(3-2*fraction)
  plan.gt3SurfaceJoinFraction=joinWeight
  -- Pruned native nodes can retain the preferred positions written in a
  -- previous frame. They may be many metres behind the car and cannot stand
  -- in for its current position when constructing a recovery trajectory.
  local anchorPosition=plan[1].pos
  local egoAnchor=false
  if parameters.gt3EgoAnchoredConnectionEnabled and apply and not traffic and joinWeight>=.999
      and ego.pos and ego.dirVec and parameters.gt3SurfaceConnectionEnabled~=false and plan[2] then
    local nextPosition=xyz(plan[2].pos);local currentPosition=xyz(ego.pos);local forward=xyz(ego.dirVec)
    local ahead=0
    for k=1,3 do ahead=ahead+(nextPosition[k]-currentPosition[k])*forward[k] end
    -- Do not create a backwards first segment while native pruning catches up.
    if ahead>.1 then anchorPosition=ego.pos;egoAnchor=true end
  end
  local anchor=M.projectPreferred(anchorPosition)
  if not anchor then egoAnchor=false end
  plan.gt3SurfaceConnectionEgoAnchored=egoAnchor
  if egoAnchor then
    plan[1].pos:set(ego.pos);changes=changes+1
  end
  local connectionLength=max(12,min(40,(ego.speed or 0)*.7))
  local connectionOffset,connectionSlope=0,0
  plan.gt3SurfaceConnectionUsesFrontVelocity=false
  local connectionDelta,connectionDerivative={0,0},{0,0}
  local recovery,transportDerivative,transportSlope
  if anchor and apply and not traffic and ego.dirVec and parameters.gt3SurfaceConnectionEnabled~=false then
    local p=xyz(anchorPosition)
    local direction,usesFrontVelocity=M.connectionDirection(ego,parameters)
    plan.gt3SurfaceConnectionUsesFrontVelocity=usesFrontVelocity
    local anchorRefX = (tacticalActive and anchor.center and anchor.left) and (anchor.center[1] - anchor.left[1] * tacticalLatOffset) or anchor.preferred[1]
    local anchorRefY = (tacticalActive and anchor.center and anchor.left) and (anchor.center[2] - anchor.left[2] * tacticalLatOffset) or anchor.preferred[2]
    connectionOffset=(p[1]-anchorRefX)*anchor.left[1]+(p[2]-anchorRefY)*anchor.left[2]
    for k=1,2 do connectionDelta[k]=p[k]-(k==1 and anchorRefX or anchorRefY) end
    if egoAnchor then
      local offset=(p[1]-anchor.center[1])*anchor.left[1]+(p[2]-anchor.center[2])*anchor.left[2]
      local right=cross(xyz(ego.dirVec),xyz(ego.upVec or anchor.up))
      local footprint=M.footprint(p,ego.dirVec,right,M.profile.vehicle.widthM,M.profile.vehicle.lengthM)
      local body=footprint.complete and min(footprint.minClearanceL,footprint.minClearanceR) or .05
      -- A car already inside the planning reserve cannot instantaneously
      -- teleport back to it. Carry only its observed initial violation through
      -- a C2 decay; restore the full existing margin at the end of the join.
      recovery={lowAllowanceM=max(0,anchor.low-offset),highAllowanceM=max(0,offset-anchor.high),
        bodyAllowanceM=max(0,.05-body),deltaXY={connectionDelta[1],connectionDelta[2]}}
      plan.gt3SurfaceConnectionMarginRecoveryM=max(recovery.lowAllowanceM,recovery.highAllowanceM,recovery.bodyAllowanceM)
    end
    local forward=dot(direction,anchor.tangent)
    if forward>.7 then
      connectionSlope=dot(direction,anchor.left)/forward-dot(anchor.tangent,anchor.left)
      for k=1,2 do connectionDerivative[k]=(direction[k]-anchor.tangent[k])*anchor.parameterSpeed end
    end
    local zone=parameters.gt3HeadingTransportZone
    if zone and current and not current.junction and not anchor.junction
      and not tacticalActive and not egoAnchor and joinWeight>=.999 and ego.speed>=40
      and current.s>zone[1] and current.s<zone[2]
      and abs(ego.rightVec:dot(ego.vel))<ego.speed*.07 then
      local length=M.profile.lengthM
      local gap=abs((current.s-anchor.s+length*.5)%length-length*.5)
      if gap>=3 and gap<=25 then
        local weight=min(1,(current.s-zone[1])/80,(zone[2]-current.s)/80)
        local rotated=M.transportDirection(direction,current,anchor,weight)
        local rotatedForward=rotated and dot(rotated,anchor.tangent)
        if rotatedForward and rotatedForward>.7 then
          transportDerivative={}
          transportSlope=dot(rotated,anchor.left)/rotatedForward-dot(anchor.tangent,anchor.left)
          for k=1,2 do transportDerivative[k]=(rotated[k]-anchor.tangent[k])*anchor.parameterSpeed end
        end
      end
    end
  end
  if anchor and apply and not traffic and ego.dirVec and parameters.gt3SurfaceConnectionEnabled~=false then
    local forceContext
    if egoAnchor and M.activeForce(parameters) then
      local condition,reserve=M.gripCondition(ego,parameters)
      forceContext={speedSq=(ego.speed or 0)^2,conditionScale=condition,
        frictionMult=parameters.staticFrictionCoefMult or 1,gripReserve=reserve}
    end
    local joinedClearAir=not tacticalActive and not egoAnchor and joinWeight>=.999
    local preferSmooth=joinedClearAir and not anchor.junction
    local selected=M.selectConnection(anchor,connectionDelta,connectionDerivative,connectionLength,
      state.connectionLength,forceContext,recovery,preferSmooth)
    if transportDerivative and preferSmooth then
      local improvement=4/(ego.speed*ego.speed)
      if selected.peakAddedCurvature>improvement then
        local alternative=M.selectConnection(anchor,connectionDelta,transportDerivative,connectionLength,
          state.connectionLength,nil,nil,true)
        if alternative.minimumStrictClearance>=max(.35,selected.minimumStrictClearance-.15)
          and alternative.peakAddedCurvature+improvement<selected.peakAddedCurvature then
          selected=alternative
          connectionDerivative=transportDerivative
          connectionSlope=transportSlope
          plan.gt3SurfaceConnectionHeadingTransport=true
        end
      end
    end
    if joinedClearAir and anchor.junction and M.profile.lineReference=='front' and not M.profile.restoredBaseline then
      local junction=M.selectConnection(anchor,connectionDelta,connectionDerivative,connectionLength,state.connectionLength,nil,nil,true)
      if junction.minimumStrictClearance>=.35 and junction.peakAddedCurvature<selected.peakAddedCurvature-.003 then
        selected=junction
        plan.gt3SurfaceJunctionJoinSmoothed=true
      end
    elseif preferSmooth and not plan.gt3SurfaceConnectionHeadingTransport
      and M.exitKerbApproach and M.exitKerbApproach[anchor.index] then
      local kerb=M.selectConnection(anchor,connectionDelta,connectionDerivative,connectionLength,
        state.connectionLength,nil,nil,true,true)
      if kerb.usesExitKerb and kerb.strictFeasible and (not selected.strictFeasible
          or kerb.peakAddedCurvature<selected.peakAddedCurvature-.003) then
        selected=kerb
        plan.gt3SurfaceConnectionUsesExitKerb=true
      end
    end
    state.connectionLength=selected.length
    connectionLength=selected.length
    plan.gt3SurfaceConnectionFeasible=selected.strictFeasible
    plan.gt3SurfaceConnectionClearance=selected.minimumStrictClearance
    plan.gt3SurfaceConnectionRecoveryFeasible=selected.feasible
    plan.gt3SurfaceConnectionSamplingStep=selected.samplingStepM
    plan.gt3SurfaceConnectionForceChecked=selected.forceChecked
    plan.gt3SurfaceConnectionForceFeasible=selected.forceFeasible
    plan.gt3SurfaceConnectionForceUtilization=selected.peakForceUtilization
    plan.gt3SurfaceConnectionPeakAddedCurvature=selected.peakAddedCurvature
    if parameters.gt3SoloForcePlanEnabled and preferSmooth and selected.strictFeasible
      and selected.minimumStrictClearance>=.35 and not selected.usesExitKerb then
      plan.gt3SoloForceConnection={anchor=anchor,delta=connectionDelta,
        derivative=connectionDerivative,length=connectionLength}
    end
  end
  plan.gt3SurfaceConnectionLength=connectionLength
  plan.gt3SurfaceConnectionOffset=connectionOffset
  plan.gt3SurfaceConnectionSlope=connectionSlope
  for i=1,plan.planCount do
    local n=plan[i];local original=n.posOrig or n.pos
    local cached=n.gt3SurfaceProjection
    if not cached or cached.generation~=M.generation or (original.x-cached.x)^2+(original.y-cached.y)^2+(original.z-cached.z)^2>1e-6 then
      local sample=M.project(original)
      n.gt3SurfaceProjection=sample and {generation=M.generation,x=original.x,y=original.y,z=original.z,sample=sample} or nil
      cached=n.gt3SurfaceProjection
    end
    local sample=(i==1 and egoAnchor) and M.project(ego.pos) or (cached and cached.sample)
    n.gt3SurfaceSample=sample;n.gt3SurfaceBlend=(i==1 and egoAnchor) and joinWeight or 0
    n.gt3ConnectionActive=i==1 and egoAnchor;n.gt3SurfaceClipped=false
    n.gt3ForceConnectionDistance=i==1 and plan.gt3SoloForceConnection and 0 or nil
    if sample and i>1 and apply then
      -- Once joined, the near-field must follow the same verified line as the
      -- far-field. A per-frame distance blend left the steering target mostly
      -- on the old native line forever while forecasting a different line.
      local tacticalLatOffset = plan.gt3DefenseTarget or plan.gt3AttackTarget
      local targetX = sample.preferred[1]
      local targetY = sample.preferred[2]
      if tacticalLatOffset and sample.center and sample.left then
        -- tacticalLatOffset is measured along plan[i].normal (track RIGHT, positive right / negative left).
        -- sample.left points to track LEFT, so track RIGHT is -sample.left.
        targetX = sample.center[1] - sample.left[1] * tacticalLatOffset
        targetY = sample.center[2] - sample.left[2] * tacticalLatOffset
      end
      local weight=traffic and 0 or joinWeight
      local x=lerp(n.pos.x,targetX,weight);local y=lerp(n.pos.y,targetY,weight)
      local connectionDistance
      if anchor and not traffic and ego.dirVec and parameters.gt3SurfaceConnectionEnabled~=false then
        local distance=(sample.s-anchor.s+M.profile.lengthM*.5)%M.profile.lengthM-M.profile.lengthM*.5
        connectionDistance=distance
        if distance>=0 and distance<connectionLength then
          -- Match the full planar anchor, including phase displacement along
          -- the spline. A lateral-only connection still left a short kink.
          x=x+M.connectionOffset(distance,connectionLength,connectionDelta[1],connectionDerivative[1])*weight
          y=y+M.connectionOffset(distance,connectionLength,connectionDelta[2],connectionDerivative[2])*weight
          n.gt3ConnectionActive=true
          n.gt3ForceConnectionDistance=connectionDistance
        end
      end
      -- Restore the surveyed planning margin continuously from any observed
      -- initial departure. Strict and recovery feasibility remain separate.
      local offset=(x-sample.center[1])*sample.left[1]+(y-sample.center[2])*sample.left[2]
      local low,high=M.connectionBounds(sample,connectionLength,connectionDistance,recovery,plan.gt3SurfaceConnectionUsesExitKerb)
      local clipped=max(low,min(high,offset));local delta=clipped-offset
      n.gt3SurfaceClipped=abs(delta)>1e-6
      x=x+sample.left[1]*delta;y=y+sample.left[2]*delta
      local preferredOffset=(sample.preferred[1]-sample.center[1])*sample.left[1]+(sample.preferred[2]-sample.center[2])*sample.left[2]
      local bankSlope=-dot(sample.up,sample.left)/max(.1,sample.up[3])
      local z=sample.preferred[3]+(clipped-preferredOffset)*bankSlope
      if (n.pos.x-x)^2+(n.pos.y-y)^2+(n.pos.z-z)^2>1e-10 then
        n.pos:set(x,y,z);changes=changes+1
      end
      n.gt3SurfaceBlend=weight
    end
    if sample and apply and n.normal and (i>1 or egoAnchor) then
      n.lateralXnorm=(n.pos.x-original.x)*n.normal.x+(n.pos.y-original.y)*n.normal.y+(n.pos.z-original.z)*n.normal.z
    end
  end
  if apply and changes>0 then
    for i=2,plan.planCount do local n=plan[i];n.vec:setSub2(plan[i-1].pos,n.pos);n.vec.z=0;n.dirVec:setScaled2(n.vec,1/n.vec:lengthGuarded()) end
  end
  plan.gt3SurfaceMode=apply and (traffic and 'baseline_traffic_native' or 'experimental_650_line') or 'shadow'
  plan.gt3SurfaceLineChanges=changes;return changes
end
function M.rawMu(speed)
  local bins=M.profile.frictionBins
  if speed<=bins[1].speedMps then return bins[1].mu end
  for i=2,#bins do if speed<=bins[i].speedMps then
    return lerp(bins[i-1].mu,bins[i].mu,(speed-bins[i-1].speedMps)/(bins[i].speedMps-bins[i-1].speedMps))
  end end
  return bins[#bins].mu
end
function M.forceBudget(speedSq,data)
  local model=M.profile;local speed=sqrt(max(0,speedSq))
  -- The solved surface ceiling is a tyre-force boundary, not a usable target.
  -- Keep a small, explicit reserve for line-tracking error and transient load
  -- transfer.  The reserve affects force, rather than applying an unrelated
  -- speed cap, so straights retain the fast experimental baseline.
  -- frictionBins already carry a conservative percentile of measured grip;
  -- stacking another *0.95 on the reserve double-discounted corners by ~7
  -- percent of speed while live grip measured 15-20 percent above the budget
  -- (run 20261111T044459Z: 1.53-1.64 G measured vs ~1.27 G budgeted at
  -- Kallenhard, where the car cornered at 0.1-0.4 G of its own capability).
  local mu=M.rawMu(speed)*data.conditionScale*data.frictionMult*(data.gripReserve or .93)
  local compression=min(speedSq*data.kN,data.maximumCompression or math.huge)
  local normal=compression+G*data.up[3]+model.downforceCoefficient*(data.aeroScale or 1)
    *min(speedSq,model.calibratedMaxSpeedMps^2)
  normal=min(normal,data.measuredNormalLoad or math.huge)
  local lateral=speedSq*data.kL+G*data.lateral[3]
  local available=sqrt(max(0,(mu*max(0,normal))^2-lateral*lateral))
  return available,normal,lateral,mu
end
function M.gripCondition(ego,parameters)
  local condition=min(1,(ego.gt3BaseFrictionCoef or ego.staticFrictionCoef or 1)/max(.1,parameters.staticFrictionCoefMult or 1)/M.rawMu(ego.speed or 0))
  -- KTS applies its effective multiplier directly to each wheel.  BeamNG's
  -- static-friction getter intentionally does not reflect this.  When KTS is
  -- absent, leave authority at one: a missing extension is not evidence of
  -- cold tyres and must not slow the regular experimental baseline.
  local thermals=extensions and rawget(extensions,'luukstyrethermalsandwear')
  local applied=ego.gt3SelectedTireGrip or (thermals and thermals._gripRefresh and thermals._gripRefresh.applied)
  local thermalGrip,count=math.huge,0
  for _,value in pairs(applied or {}) do
    if type(value)=='number' and value>0 and value<=2 then thermalGrip=min(thermalGrip,value);count=count+1 end
  end
  M.thermalGripMultiplier=count>=4 and thermalGrip or 1
  M.thermalGripAvailable=count>=4
  condition=condition*M.thermalGripMultiplier
  -- Drivers choose how close to the same measured grip limit they plan to
  -- corner. Test overrides still select one common setting for a matched run.
  local reserve=parameters.gt3SurfaceGripReserveOverride
    or min(parameters.gt3SurfaceGripReserve or .93, parameters.gt3DriverCornerReserve or 1)
  local gripReserve=max(.85,min(1,reserve))
  M.gripReserveActive=gripReserve
  return condition,gripReserve
end
function M.annotatePlan(plan,ego,parameters)
  for i=1,plan.planCount do
    plan[i].gt3SurfaceForceActive=nil;plan[i].gt3SurfaceForce=nil
    plan[i].gt3SoloForceGeometry=nil
  end
  if not M.profile or not parameters.gt3RaceEnabled then return end
  local condition,gripReserve=M.gripCondition(ego,parameters)
  local tactical=plan.gt3BaselineTraffic or plan.gt3DefenseTarget or plan.gt3AttackTarget
  local function altered(point)
    return point and (point.gt3ConnectionActive or point.gt3SurfaceClipped
      or (point.gt3SurfaceBlend and point.gt3SurfaceBlend<.999))
  end
  for i=1,plan.planCount do
    local n=plan[i];local s=n.gt3SurfaceSample
    if s then
      -- During a merge or traffic maneuver the car follows the actual plan,
      -- not the preferred spline. Budget its curvature before granting the
      -- surveyed line's corner speed or combined braking force.
      local before,after=plan[i-1],plan[i+1]
      local actualPath=tactical or altered(n) or altered(before) or altered(after)
      local stencilClipped=n.gt3SurfaceClipped or (before and before.gt3SurfaceClipped)
        or (after and after.gt3SurfaceClipped)
      -- The normal join checks the swept footprint. Each node then solves
      -- its own force boundary below. If a continuous force check was made
      -- during the join, respect its separate veto as well.
      n.gt3SurfaceAeroEligible=not tactical and not stencilClipped and (not actualPath
        or (plan.gt3SurfaceConnectionFeasible and plan.gt3SurfaceConnectionForceFeasible~=false
          and not plan.gt3SurfaceConnectionUsesExitKerb))
      n.gt3SurfacePaceVerified=n.gt3SurfaceAeroEligible and not s.junction and (not actualPath
        or ((plan.gt3SurfaceConnectionClearance or 0)>=.35
          and (plan.gt3SurfaceConnectionPeakAddedCurvature or math.huge)<=.003))
      n.gt3SurfaceForceGeometry=actualPath and 'actual_path' or 'preferred_spline'
      local continuous
      if parameters.gt3SoloForcePlanEnabled and not tactical and not stencilClipped and not s.junction
        and plan.gt3SoloForceConnection and n.gt3ForceConnectionDistance then
        continuous=M.connectionGeometry(plan.gt3SoloForceConnection,n.gt3ForceConnectionDistance)
      end
      if not actualPath or continuous then
        n.gt3SoloForceGeometry=parameters.gt3SoloForcePlanEnabled and not s.junction or nil
      end
      if continuous then
        -- Retain the more restrictive surveyed crest when the join changes
        -- the banking stencil. The native raw crest check still applies.
        continuous.kN=min(continuous.kN,s.kN)
        s=continuous
      elseif actualPath then
        local j=max(2,min(plan.planCount-1,i))
        local a,b,c=plan[j-1],plan[j],plan[j+1]
        if a and b and c then
          local pa,pb,pc=xyz(a.pos),xyz(b.pos),xyz(c.pos)
          local ab,bc={},{}
          for k=1,3 do ab[k]=pb[k]-pa[k];bc[k]=pc[k]-pb[k] end
          local la,lb=sqrt(dot(ab,ab)),sqrt(dot(bc,bc))
          if la>.1 and lb>.1 then
            local tangent=normalized({pc[1]-pa[1],pc[2]-pa[2],pc[3]-pa[3]})
            local lateral=normalized(cross(s.up,tangent));local curvature={}
            for k=1,3 do curvature[k]=2*(bc[k]/lb-ab[k]/la)/(la+lb) end
            local kL = dot(curvature,lateral)
            kL = max(-0.15, min(0.15, kL))
            s={kL=kL,kN=s.kN,up=s.up,lateral=lateral,tangent=tangent,s=s.s}
          end
        end
      end
      local data={kL=s.kL,kN=s.kN,up=s.up,lateral=s.lateral,tangent=s.tangent,conditionScale=condition,frictionMult=parameters.staticFrictionCoefMult or 1,gripReserve=gripReserve,s=s.s}
      n.gt3SurfaceForce=data;n.gt3SurfaceForceActive=M.activeForce(parameters)
      local key=n.gt3SurfaceCeilingKey
      if not key or key.generation~=M.generation or key.kL~=data.kL or key.kN~=data.kN or key.condition~=condition or key.frictionMult~=data.frictionMult or key.gripReserve~=data.gripReserve then
        local function feasible(speed)
          local _,normal,lateral,mu=M.forceBudget(speed*speed,data)
          return normal>=M.profile.minimumNormalLoadG*G and abs(lateral)<=mu*normal
        end
        local previous=0;local ceiling=math.huge
        for j=1,100 do
          local speed=j*1.5
          if not feasible(speed) then
            local lo,hi=previous,speed
            for _=1,24 do local mid=(lo+hi)*.5;if feasible(mid) then lo=mid else hi=mid end end
            ceiling=lo;break
          end
          previous=speed
        end
        n.gt3SurfaceCeiling=ceiling
        n.gt3SurfaceCeilingKey={generation=M.generation,kL=data.kL,kN=data.kN,condition=condition,frictionMult=data.frictionMult,gripReserve=data.gripReserve}
      end
    end
  end
end
function M.applyCeiling(n)
  if not M.profile or not n.gt3SurfaceForceActive or not n.gt3SurfaceCeiling then return end
  n.gt3LegacySpeedCeiling=sqrt(max(0,n.speed))
  local ceiling=min(n.gt3SurfaceCeiling,1e6) -- finite unconstrained sentinel for JSON diagnostics
  local ceilingSq=ceiling*ceiling
  if ceilingSq < n.speed then
    n.speed=ceilingSq
    n.gt3HorizontalSpeed=min(n.gt3HorizontalSpeed or math.huge,ceiling)
    n.gt3ConstraintReason='physical_surface_force';n.gt3ConstraintPathIndex=n.pathidx
  end
end
-- Aero-aware corner ceiling.
--
-- forceBudget() solves the lateral force boundary with the aero load term
-- (normal = v^2*kN + g + downforce*v^2). That downforce is real grip, and the
-- legacy ceiling (acc_max / curvature) has no way to represent it, so every
-- fast corner was planned at a constant-g speed the car can comfortably beat:
-- on run 20261118T170448Z the surveyed boundary allowed 1.06x legacy at
-- 100 km/h but 1.17-1.22x at 200-250 km/h, which is exactly where the lap was
-- losing time. applyCeiling() only ever tightens, so the surplus was computed
-- and then discarded.
--
-- Raise the legacy ceiling when both shape estimates agree. A fully joined
-- connection can use a smaller uplift if its actual path passed the
-- surveyed footprint check and the node force solve. Traffic and unverified rejoins
-- retain the native ceiling.
function M.downforceCeiling(n,legacySpeed,pace)
  local ceiling=n.gt3SurfaceCeiling
  if not M.profile or not n.gt3SurfaceForceActive or not ceiling or not legacySpeed or legacySpeed<=0 then return legacySpeed end
  if legacySpeed>100 then return legacySpeed end -- 360 km/h: no corner, no aero raise
  local connection=n.gt3SurfaceForceGeometry=='actual_path'
  if n.gt3SurfaceAeroEligible~=true or (not connection and n.gt3SurfaceForceGeometry~='preferred_spline') then return legacySpeed end
  if (n.gt3SurfaceBlend or 0)<.999 then return legacySpeed end
  local k=abs(n.curvature or 0)
  local data=n.gt3SurfaceForce
  local kL=data and abs(data.kL or 0) or 0
  local ratio=kL/max(k,1e-9)
  if k<1e-9 or ratio<(connection and .8 or .5) or ratio>(connection and 1.25 or 2.5) then return legacySpeed end
  local s2=legacySpeed*legacySpeed
  local maxSpeed=M.profile.calibratedMaxSpeedMps or 0
  local aero=M.profile.downforceCoefficient*min(s2,maxSpeed*maxSpeed)
  local staticNormal=G+max(0,(data and data.kN or 0))*s2
  -- Both lateral demand and aero load scale with squared speed. Solve for
  -- the permitted increase at the new speed. The full surface ceiling
  -- still limits it for tyre speed sensitivity, elevation and banking.
  local aeroFraction=aero/max(.4*G,staticNormal)
  local cap=min(1/sqrt(max(.5,1-aeroFraction)),connection and 1.10 or 1.26)
  -- A tactical attack push only spends headroom that the wings already
  -- provide; it can never exceed the surveyed force boundary.
  local boost=(type(pace)=='number' and pace>1) and pace or 1
  local target=legacySpeed*max(1,cap)*boost
  if not connection and ratio>=.8 and ratio<=1.25 and ceiling<95 then
    -- A fully surveyed corner with agreeing independent curvature can
    -- spend some of the mechanical grip budget while retaining tracking
    -- headroom inside the actual tyre/load solution.
    target=max(target,min(target*1.08,ceiling*.99))
  end
  n.gt3SurfaceExtraCornerSpeed=0
  if M.profile.extraCornerPaceEnabled==true and n.gt3SurfacePaceVerified
    and ratio>=.9 and ratio<=1.15 and ceiling<=maxSpeed then
    -- Spend more of the measured force budget on agreeing, clean geometry.
    -- Keep a speed reserve at the force boundary and bound each uplift from
    -- the established envelope while validating the change on track.
    local increased=max(target,min(ceiling*.99,target*1.05))
    n.gt3SurfaceExtraCornerSpeed=increased-target
    target=increased
  end
  return min(ceiling,target)
end
function M.applyAeroPace(n,legacySpeed,attackPace)
  n.gt3AeroPaceRaised=nil
  n.gt3SurfaceExtraCornerSpeed=nil
  n.gt3SurveyedCornerCeiling=nil
  local ceiling=n.gt3SurfaceCeiling
  if M.profile and M.profile.useSurveyedCornerCeilings==true and n.gt3SurfaceForceActive
    and n.gt3SurfacePaceVerified and n.gt3SurfaceForceGeometry=='preferred_spline'
    and ceiling and ceiling<=M.profile.calibratedMaxSpeedMps then
    -- On the footprint-checked spline, the live tyre/load solve already
    -- includes aero, bank, curvature and current grip. Use that result as
    -- the local ceiling without scaling the legacy curvature estimate.
    local horizontal=ceiling*.99
    local crest=n.gt3VerticalSpeed or math.huge
    local cornerSpeed=min(horizontal,crest,n.manSpeed or math.huge)
    n.gt3SurveyedCornerCeiling=horizontal
    n.gt3HorizontalSpeed=horizontal
    n.speed=cornerSpeed*cornerSpeed
    n.gt3ConstraintReason=crest<horizontal and 'crest' or 'surveyed_corner_force'
    n.gt3ConstraintPathIndex=n.pathidx
    return
  end
  local aeroSpeed=M.downforceCeiling(n,legacySpeed,attackPace)
  local horizontal=n.gt3HorizontalSpeed or legacySpeed
  if aeroSpeed<=horizontal then return end
  local crest=n.gt3VerticalSpeed or math.huge
  local cornerSpeed=min(aeroSpeed,crest,n.manSpeed or math.huge)
  if cornerSpeed*cornerSpeed<=n.speed*1.0001 then return end
  n.speed=cornerSpeed*cornerSpeed
  n.gt3HorizontalSpeed=aeroSpeed
  n.gt3ConstraintReason=aeroSpeed<crest and 'surveyed_aero_corner' or 'crest'
  n.gt3AeroPaceRaised=true
end
function M.acceleration(speedSq,n,braking)
  if not M.profile or not n.gt3SurfaceForceActive or not n.gt3SurfaceForce then return nil end
  local available=M.forceBudget(speedSq,n.gt3SurfaceForce)
  local gravity=-G*n.gt3SurfaceForce.tangent[3]
  -- Braking profile reserve: .75 made the plan decelerate far earlier and
  -- gentler than the car is capable of. A GT3 brakes near 90 percent of its
  -- available deceleration, and carrying speed deeper toward the corner is
  -- free lap time - the arrival at the corner ceiling is unchanged, only the
  -- wasted slow-approach before it disappears (run 20261111T044459Z: the
  -- Kallenhard approach feather-braked 0.08-0.15 for ~25 s at 0.1-0.4 G).
  if braking then return max(0,available*.87-gravity) end
  return max(0,available+gravity)
end

function M.brakingEntrySpeedSq(nextSpeedSq,entryCapSq,n1,n2)
  if not M.profile or (M.profile.solveBrakingEnvelope~=true
      and not (n1.gt3SoloForceGeometry and n2.gt3SoloForceGeometry)) then return nil end
  local exitDecel=M.acceleration(nextSpeedSq,n2,true)
  local entryDecel=M.acceleration(nextSpeedSq,n1,true)
  if not exitDecel or not entryDecel then return nil end
  local distance=2*n1.length
  local lo=nextSpeedSq
  local hi=min(entryCapSq,nextSpeedSq+distance*exitDecel)
  local function feasible(speedSq)
    return speedSq<=nextSpeedSq+distance*min(exitDecel,M.acceleration(speedSq,n1,true))
  end
  if hi<=lo or feasible(hi) then return hi end
  -- An estimate outside the combined tyre budget can have zero available
  -- deceleration. Keep the feasible bracket instead of falling back to the
  -- corner's exit speed for the entire preceding segment.
  while hi-lo>.05 do
    local mid=(lo+hi)*.5
    if feasible(mid) then lo=mid else hi=mid end
  end
  return lo
end
return M
