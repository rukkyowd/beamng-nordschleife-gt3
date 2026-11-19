-- Surveyed physical corridor + load-aware native planner inputs.
-- No speed/pedal replay. Opt-in line and force modes are independent.
local M={generation=0}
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
function M.configure(profile,model,config,context)
  M.profile=nil;M.grid=nil;M.generation=M.generation+1;M.error=nil;M.joinStation=nil;M.joinProgress=0;M.wasTraffic=false;M.connectionLength=nil
  if not profile or profile.kind~='gt3_physical_surface' or profile.schemaVersion~=1 then M.error='schema';return false end
  if profile.lineReference~='front' then M.error='line_reference_mismatch';return false end
  if model~=profile.vehicleModel or configKey(config)~=profile.vehicleConfig then M.error='vehicle_configuration';return false end
  if not context or not context.mapVerified or context.level~=profile.level then M.error='unverified_map';return false end
  if not profile.sourceHashes or not context.sourceHash or context.sourceHash~=profile.sourceHashes['line_candidate.json'] then M.error='model_verification_hash_mismatch';return false end
  if not context.widthM or not context.lengthM or abs(context.widthM-profile.vehicle.widthM)>.05 or abs(context.lengthM-profile.vehicle.lengthM)>.05 then M.error='vehicle_dimensions';return false end
  if not profile.stations or #profile.stations<10 or not profile.validation or profile.validation.footprintViolations~=0 or profile.validation.wallFootprintViolations~=0 then M.error='geometry_validation';return false end
  if not profile.downforceCoefficient or profile.downforceCoefficient<0 or profile.downforceCoefficient>.01 then M.error='load_coefficient';return false end
  local grid={};local size=40
  for i,a in ipairs(profile.stations) do
    local b=profile.stations[i%#profile.stations+1]
    if not a.preferredDerivative or a.low>a.high then M.error='station';return false end
    for x=math.floor(min(a.center[1],b.center[1])/size),math.floor(max(a.center[1],b.center[1])/size) do
      for y=math.floor(min(a.center[2],b.center[2])/size),math.floor(max(a.center[2],b.center[2])/size) do
        local key=x..':'..y;grid[key]=grid[key] or {};grid[key][#grid[key]+1]=i
      end
    end
  end
  M.profile=profile;M.grid=grid;return true
end
function M.load(path,model,config,context)
  return M.configure(jsonReadFile(path),model,config,context)
end
function M.activeLine(parameters) return M.profile~=nil and parameters.gt3RaceEnabled and parameters.gt3SurfaceLineEnabled==true end
function M.activeForce(parameters) return M.profile~=nil and parameters.gt3RaceEnabled and parameters.gt3SurfaceForceEnabled==true end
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
  local tangent=normalized(d1);up=normalized(up);left=normalized(left)
  local lateral=normalized(cross(up,tangent));local curvature={};local tangential=dot(tangent,d2);local speedSq=dot(d1,d1)
  for k=1,3 do curvature[k]=(d2[k]-tangent[k]*tangential)/max(1e-12,speedSq) end
  return {s=(a.s+t*ds)%model.lengthM,center=center,left=left,up=up,preferred=p,tangent=tangent,
    parameterSpeed=sqrt(speedSq),lateral=lateral,curvature=curvature,kL=dot(curvature,lateral),kN=dot(curvature,up),
    low=lerp(a.low,b.low,t),high=lerp(a.high,b.high,t),roadLow=lerp(a.roadLow,b.roadLow,t),roadHigh=lerp(a.roadHigh,b.roadHigh,t),
    junction=a.junction or b.junction,index=index,fraction=t}
end
function M.project(position)
  if not M.profile then return nil end
  local p=xyz(position);local x,y=math.floor(p[1]/40),math.floor(p[2]/40)
  local best,index,fraction
  for dx=-1,1 do for dy=-1,1 do
    for _,i in ipairs(M.grid[(x+dx)..':'..(y+dy)] or {}) do
      local a=M.profile.stations[i].center;local b=M.profile.stations[i%#M.profile.stations+1].center
      local vx,vy,vz=b[1]-a[1],b[2]-a[2],b[3]-a[3]
      local t=max(0,min(1,((p[1]-a[1])*vx+(p[2]-a[2])*vy+(p[3]-a[3])*vz)/max(1e-12,vx*vx+vy*vy+vz*vz)))
      local d=(p[1]-a[1]-t*vx)^2+(p[2]-a[2]-t*vy)^2+(p[3]-a[3]-t*vz)^2
      if not best or d<best then best,index,fraction=d,i,t end
    end
  end end
  if not best or best>144 then return nil end
  local result=M.sample(index,fraction);result.distanceM=sqrt(best)
  if abs(p[3]-result.center[3])>2 then return nil end
  return result
end
-- Quintic lateral connection: preserve initial offset and heading, then
-- meet the reference with zero offset, slope and second derivative.
function M.connectionOffset(distance,length,offset,slope)
  local t=max(0,min(1,distance/max(.1,length)))
  local t2,t3=t*t,t*t*t;local t4,t5=t3*t,t3*t*t
  return offset*(1-10*t3+15*t4-6*t5)+length*slope*(t-6*t3+8*t4-3*t5)
end
function M.sampleAtStation(station)
  local rows=M.profile.stations;station=station%M.profile.lengthM
  local lo,hi=1,#rows
  while lo<hi do local mid=math.floor((lo+hi+1)/2);if rows[mid].s<=station then lo=mid else hi=mid-1 end end
  local nextS=rows[lo%#rows+1].s;if nextS<=rows[lo].s then nextS=nextS+M.profile.lengthM end
  return M.sample(lo,(station-rows[lo].s)/(nextS-rows[lo].s))
end
function M.projectPreferred(position)
  local p=xyz(position);local reading=M.project(position)
  if not reading then return nil end
  for _=1,5 do
    local delta={p[1]-reading.preferred[1],p[2]-reading.preferred[2],p[3]-reading.preferred[3]}
    local step=dot(delta,reading.tangent)/max(.1,reading.parameterSpeed)
    if abs(step)<1e-4 then break end
    reading=M.sampleAtStation(reading.s+max(-10,min(10,step)))
  end
  return reading
end
function M.connectionPoint(anchor,delta,derivative,length,distance)
  local s=M.sampleAtStation(anchor.s+distance)
  local x=s.preferred[1]+M.connectionOffset(distance,length,delta[1],derivative[1])
  local y=s.preferred[2]+M.connectionOffset(distance,length,delta[2],derivative[2])
  local offset=(x-s.center[1])*s.left[1]+(y-s.center[2])*s.left[2]
  local preferred=(s.preferred[1]-s.center[1])*s.left[1]+(s.preferred[2]-s.center[2])*s.left[2]
  local z=s.preferred[3]-(offset-preferred)*dot(s.up,s.left)/max(.1,s.up[3])
  return {x,y,z},s,min(offset-s.low,s.high-offset)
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
function M.selectConnection(anchor,delta,derivative,preferredLength,previousLength)
  local best,previous
  local lengths={preferredLength,preferredLength*.75,preferredLength*1.3,preferredLength*.5,preferredLength*1.7}
  -- A spatially smooth curve is not temporally smooth if its length switches
  -- between discrete candidates on every frame. But first-feasible return made
  -- short merges ratchet and stick: a launch-speed connection length stayed
  -- set at 7 m even at 100 km/h, forcing tight plan kinks into the ceiling.
  -- Evaluate every candidate and retain the previous length only while its
  -- clearance stays close to the best feasible merge.
  if previousLength then table.insert(lengths,1,previousLength) end
  for _,length in ipairs(lengths) do
    length=max(6,min(60,length))
    local clearance=math.huge;local checks=math.ceil(length)
    for i=0,checks do
      local distance=length*i/checks
      local p,s,reserve=M.connectionPoint(anchor,delta,derivative,length,distance)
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
      local calibration=M.profile.steeringCalibration
      local lever=M.profile.frontReferenceToRearAxleM or (calibration and calibration.frontReferenceToRearAxleM) or 0
      local right;direction,right=M.frontBodyFrame(direction,s.up,dot(vector,lateral),lever)
      local footprint=M.footprint(p,direction,right,M.profile.vehicle.widthM,M.profile.vehicle.lengthM)
      local body=footprint.complete and min(footprint.minClearanceL,footprint.minClearanceR) or -math.huge
      clearance=min(clearance,reserve,body-.05)
    end
    local candidate={length=length,minimumClearance=clearance,feasible=clearance>=0,samplingStepM=length/checks}
    if not best or (candidate.feasible and not best.feasible)
        or (candidate.feasible==best.feasible and clearance>best.minimumClearance) then best=candidate end
    if previousLength and length==max(6,min(60,previousLength)) then previous=candidate end
  end
  local chosen=best
  if previous and previous.feasible and best and best.feasible
      and best.minimumClearance-previous.minimumClearance<0.25 then chosen=previous end
  return chosen
end
function M.applyLine(plan,ego,parameters)
  plan.gt3SurfaceLineChanges=0;plan.gt3SurfaceMode=M.profile and 'shadow' or 'unavailable'
  if not M.profile or not parameters.gt3RaceEnabled then return 0 end
  local apply=M.activeLine(parameters);local changes=0
  local traffic=(plan.offset and abs(plan.offset)>.05) or (plan.trafficMinProjSpeed and plan.trafficMinProjSpeed<ego.speed)
  local current=M.project(ego.pos or plan[1].pos)
  if not apply or (traffic and not M.wasTraffic) then M.joinStation=nil;M.joinProgress=0 end
  local joinLength=max(0,parameters.gt3SurfaceLineJoinM or 30)
  if current and apply and not traffic then
    if M.joinStation then
      local delta=(current.s-M.joinStation+M.profile.lengthM*.5)%M.profile.lengthM-M.profile.lengthM*.5
      M.joinProgress=min(joinLength,max(0,(M.joinProgress or 0)+delta))
    end
    M.joinStation=current.s
  end
  M.wasTraffic=traffic
  local fraction=joinLength>0 and min(1,(M.joinProgress or 0)/joinLength) or 1
  local joinWeight=fraction*fraction*(3-2*fraction)
  plan.gt3SurfaceJoinFraction=joinWeight
  local anchor=M.project(plan[1].pos)
  local connectionLength=max(12,min(40,(ego.speed or 0)*.7))
  local connectionOffset,connectionSlope=0,0
  local connectionDelta,connectionDerivative={0,0},{0,0}
  if anchor and apply and not traffic and ego.dirVec and parameters.gt3SurfaceConnectionEnabled~=false then
    local p=xyz(plan[1].pos);local direction=xyz(ego.dirVec)
    local calibration=M.profile.steeringCalibration
    if calibration and calibration.frontFromOriginM and ego.vel and ego.upVec and ego.yawRate then
      local velocity=xyz(ego.vel);local bodyLeft=cross(xyz(ego.upVec),direction)
      for k=1,3 do velocity[k]=velocity[k]+bodyLeft[k]*ego.yawRate*calibration.frontFromOriginM end
      if dot(velocity,velocity)>9 then direction=normalized(velocity) end
    end
    connectionOffset=(p[1]-anchor.preferred[1])*anchor.left[1]+(p[2]-anchor.preferred[2])*anchor.left[2]
    for k=1,2 do connectionDelta[k]=p[k]-anchor.preferred[k] end
    local forward=dot(direction,anchor.tangent)
    if forward>.7 then
      connectionSlope=dot(direction,anchor.left)/forward-dot(anchor.tangent,anchor.left)
      for k=1,2 do connectionDerivative[k]=(direction[k]-anchor.tangent[k])*anchor.parameterSpeed end
    end
  end
  if anchor and apply and not traffic and ego.dirVec and parameters.gt3SurfaceConnectionEnabled~=false then
    local selected=M.selectConnection(anchor,connectionDelta,connectionDerivative,connectionLength,M.connectionLength)
    M.connectionLength=selected.length
    connectionLength=selected.length
    plan.gt3SurfaceConnectionFeasible=selected.feasible
    plan.gt3SurfaceConnectionClearance=selected.minimumClearance
    plan.gt3SurfaceConnectionSamplingStep=selected.samplingStepM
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
    local sample=cached and cached.sample
    n.gt3SurfaceSample=sample;n.gt3SurfaceBlend=0;n.gt3ConnectionActive=false
    if sample and i>1 and apply then
      -- Once joined, the near-field must follow the same verified line as the
      -- far-field. A per-frame distance blend left the steering target mostly
      -- on the old native line forever while forecasting a different line.
      local weight=joinWeight
      if traffic then weight=0 end
      local x=lerp(n.pos.x,sample.preferred[1],weight);local y=lerp(n.pos.y,sample.preferred[2],weight)
      if anchor and not traffic and ego.dirVec and parameters.gt3SurfaceConnectionEnabled~=false then
        local distance=(sample.s-anchor.s+M.profile.lengthM*.5)%M.profile.lengthM-M.profile.lengthM*.5
        if distance>=0 and distance<connectionLength then
          -- Match the full planar anchor, including phase displacement along
          -- the spline. A lateral-only connection still left a short kink.
          x=x+M.connectionOffset(distance,connectionLength,connectionDelta[1],connectionDerivative[1])*weight
          y=y+M.connectionOffset(distance,connectionLength,connectionDelta[2],connectionDerivative[2])*weight
          n.gt3ConnectionActive=true
        end
      end
      local offset=(x-sample.center[1])*sample.left[1]+(y-sample.center[2])*sample.left[2]
      local clipped=max(sample.low,min(sample.high,offset));local delta=clipped-offset
      x=x+sample.left[1]*delta;y=y+sample.left[2]*delta
      local preferredOffset=(sample.preferred[1]-sample.center[1])*sample.left[1]+(sample.preferred[2]-sample.center[2])*sample.left[2]
      local bankSlope=-dot(sample.up,sample.left)/max(.1,sample.up[3])
      local z=sample.preferred[3]+(clipped-preferredOffset)*bankSlope
      if (n.pos.x-x)^2+(n.pos.y-y)^2+(n.pos.z-z)^2>1e-10 then
        n.pos:set(x,y,z);changes=changes+1
      end
      if n.normal then n.lateralXnorm=(n.pos.x-original.x)*n.normal.x+(n.pos.y-original.y)*n.normal.y+(n.pos.z-original.z)*n.normal.z end
      n.gt3SurfaceBlend=weight
    end
  end
  if apply and changes>0 then
    for i=2,plan.planCount do local n=plan[i];n.vec:setSub2(plan[i-1].pos,n.pos);n.vec.z=0;n.dirVec:setScaled2(n.vec,1/n.vec:lengthGuarded()) end
  end
  plan.gt3SurfaceMode=apply and (traffic and 'physical_corridor_traffic' or 'physical_line') or 'shadow'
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
-- Native ego.pos is the front reference. Sample the four body corners at
-- their own stations; a center-only width subtraction misses yaw and bends.
-- This is an estimated rectangle against surveyed cross-sections, not a
-- collision query or a continuous swept-volume guarantee.
function M.footprint(front,direction,right,width,length)
  local p,d,r=xyz(front),xyz(direction),xyz(right)
  local result={minClearanceL=math.huge,minClearanceR=math.huge,corners={},complete=true}
  for _,rear in ipairs({0,1}) do for _,side in ipairs({-1,1}) do
    local point={}
    for k=1,3 do point[k]=p[k]-d[k]*length*rear+r[k]*width*.5*side end
    local s=M.project(point)
    if s then
      local offset=(point[1]-s.center[1])*s.left[1]+(point[2]-s.center[2])*s.left[2]
      local l,h=s.roadHigh-offset,offset-s.roadLow
      result.minClearanceL=min(result.minClearanceL,l);result.minClearanceR=min(result.minClearanceR,h)
      result.corners[#result.corners+1]={posXYZ=point,stationM=s.s,clearanceL=l,clearanceR=h}
    else result.complete=false end
  end end
  if not result.complete then result.minClearanceL=nil;result.minClearanceR=nil end
  return result
end
function M.forceBudget(speedSq,data)
  local model=M.profile;local speed=sqrt(max(0,speedSq))
  local mu=M.rawMu(speed)*data.conditionScale*data.frictionMult*.95
  local normal=speedSq*data.kN+G*data.up[3]+model.downforceCoefficient*min(speedSq,model.calibratedMaxSpeedMps^2)
  local lateral=speedSq*data.kL+G*data.lateral[3]
  local available=sqrt(max(0,(mu*max(0,normal))^2-lateral*lateral))
  return available,normal,lateral,mu
end
function M.annotatePlan(plan,ego,parameters)
  for i=1,plan.planCount do plan[i].gt3SurfaceForceActive=nil;plan[i].gt3SurfaceForce=nil end
  if not M.profile or not parameters.gt3RaceEnabled then return end
  local condition=min(1,(ego.gt3BaseFrictionCoef or ego.staticFrictionCoef or 1)/max(.1,parameters.staticFrictionCoefMult or 1)/M.rawMu(ego.speed or 0))
  -- Kagoni applies this multiplier through setFrictionThermalSensitivity;
  -- the raw static-friction getter does not include it (stationary A/B).
  -- Read the applied authority, not the target or HUD temperature.
  local thermals=extensions and extensions.luukstyrethermalsandwear
  local applied=ego.gt3SelectedTireGrip or (thermals and thermals._gripRefresh and thermals._gripRefresh.applied)
  local thermalGrip,count=math.huge,0
  for _,value in pairs(applied or {}) do
    if type(value)=='number' and value>0 and value<=2 then thermalGrip=min(thermalGrip,value);count=count+1 end
  end
  M.thermalGripMultiplier=count>=4 and thermalGrip or 1
  M.thermalGripAvailable=count>=4
  condition=condition*M.thermalGripMultiplier
  for i=1,plan.planCount do
    local n=plan[i];local sample=n.gt3SurfaceSample
    n.gt3SurfaceForceActive=nil;n.gt3SurfaceForce=nil
    if sample then
      local kL,kN=sample.kL,sample.kN
      -- The first node remains the moving ego anchor, not a displaced line
      -- node. Its blend is zero by design. Once joined, budget the continuous
      -- surveyed spline here too; fitting its tiny anchor triangle produced
      -- impossible curvature spikes and alternating brake requests.
      local blend=i==1 and plan.gt3SurfaceJoinFraction or n.gt3SurfaceBlend
      if not M.activeLine(parameters) or (blend or 0)<.999 or n.gt3ConnectionActive or (i==1 and plan[2] and plan[2].gt3ConnectionActive) then
        local a,b,c=plan[max(1,i-1)],n,plan[min(plan.planCount,i+1)]
        if i==1 then a,b,c=plan[1],plan[2],plan[3] end
        if i==plan.planCount then a,b,c=plan[i-2],plan[i-1],plan[i] end
        if a and b and c then
          local first={b.pos.x-a.pos.x,b.pos.y-a.pos.y,b.pos.z-a.pos.z}
          local second={c.pos.x-b.pos.x,c.pos.y-b.pos.y,c.pos.z-b.pos.z}
          local l1=sqrt(dot(first,first));local l2=sqrt(dot(second,second))
          local vector={0,0,0}
          if l1>.1 and l2>.1 then
            for k=1,3 do vector[k]=2*(second[k]/l2-first[k]/l1)/(l1+l2) end
          end
          kL=dot(vector,sample.lateral);kN=dot(vector,sample.up)
        end
      end
      -- The car can be displaced from the reference spline. Its planned
      -- steering path then bends more sharply while rejoining. Do not budget
      -- that correction as though the car were already on the ideal line.
      -- Use the planner's temporally filtered curvature, not a tiny raw
      -- anchor triangle; preserve the surveyed banking/normal component.
      if M.activeLine(parameters) and (plan.gt3SurfaceJoinFraction or 0)>=.999 then
        -- Adopt sustained path curvature above the surveyed line through a
        -- low-pass filter. Instantaneous adoption of transient plan sway
        -- collapsed the feasible envelope in one cycle (measured T1 spin:
        -- 34 to 19 m/s in 0.3 s). Grip consumption is preserved - the
        -- converged ceiling still budgets the demanded curvature - only its
        -- rate is limited so braking transients cannot spike it.
        local sustained=max(abs(n.curvature or 0)-abs(kL),0)
        local previous=n.gt3SustainedCurvature or 0
        n.gt3SustainedCurvature=previous+(sustained-previous)*.04/(1+.04)
        kL=(kL<0 and -1 or 1)*(abs(kL)+n.gt3SustainedCurvature)
      end
      local data={kL=kL,kN=kN,up=sample.up,lateral=sample.lateral,tangent=sample.tangent,
        conditionScale=condition,frictionMult=parameters.staticFrictionCoefMult or 1,s=sample.s}
      n.gt3SurfaceForce=data;n.gt3SurfaceForceActive=M.activeForce(parameters)
      local function feasible(speed)
        local _,normal,lateral,mu=M.forceBudget(speed*speed,data)
        return normal>=M.profile.minimumNormalLoadG*G and abs(lateral)<=mu*normal
      end
      local key=n.gt3SurfaceCeilingKey
      if not key or key.generation~=M.generation or key.kL~=kL or key.kN~=kN or key.condition~=condition or key.frictionMult~=data.frictionMult then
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
        n.gt3SurfaceCeilingKey={generation=M.generation,kL=kL,kN=kN,condition=condition,frictionMult=data.frictionMult}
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
    n.gt3HorizontalSpeed=ceiling;n.gt3VerticalSpeed=ceiling
    n.gt3ConstraintReason='physical_surface_force';n.gt3ConstraintPathIndex=n.pathidx
  end
end
function M.acceleration(speedSq,n,braking)
  if not M.profile or not n.gt3SurfaceForceActive or not n.gt3SurfaceForce then return nil end
  local available=M.forceBudget(speedSq,n.gt3SurfaceForce)
  local gravity=-G*n.gt3SurfaceForce.tangent[3]
  if braking then return max(0,available*.75-gravity) end
  return max(0,available+gravity)
end
-- Anticipatory brake demand from the solved envelope. Speed feedback alone
-- reacts after crossing a descending target; the spatial gradient requests
-- deceleration while the car is still on that target.
function M.envelopeBrakeDemand(plan,speed)
  local a,b=plan[1],plan[2]
  if not a or not b or not a.gt3SurfaceForceActive or not a.gt3SurfaceForce or not a.speed or not b.speed then return nil end
  local distance=max(.5,a.length or 0)
  local gradient=(b.speed*b.speed-a.speed*a.speed)/(2*distance)
  -- Positive local gradients at a tracking correction must not cancel
  -- overspeed braking. This branch anticipates deceleration only; native
  -- throttle control remains responsible for accelerating out of the bend.
  local desired=min(0,gradient)+2*((plan.targetSpeed or a.speed)-speed)
  local _,normal,lateral,mu=M.forceBudget(speed*speed,a.gt3SurfaceForce)
  -- The friction ellipse is shared: braking demand must reserve the grip the
  -- corner needs, or the fronts lock and the car spins (measured T1 entry).
  local longitudinalCap=sqrt(max(0,(mu*max(0,normal))^2-lateral*lateral))
  local fullBrake=max(1,.75*longitudinalCap)
  return max(0,min(1,-desired/fullBrake)),desired,gradient
end

-- Solve the segment braking inequality instead of a three-step fixed-point
-- estimate. Available braking can collapse near the lateral grip boundary.
function M.backwardSpeedSq(nextSq,ceilingSq,a,b,distance)
  if not (a.gt3SurfaceForceActive and b.gt3SurfaceForceActive) then return nil end
  local endBudget=M.acceleration(nextSq,b,true)
  local lo,hi=nextSq,max(nextSq,min(ceilingSq,nextSq+2*max(0,distance)*endBudget))
  for _=1,24 do
    local mid=(lo+hi)*.5
    local budget=min(endBudget,M.acceleration(mid,a,true))
    if mid-nextSq<=2*max(0,distance)*budget then lo=mid else hi=mid end
  end
  return min(ceilingSq,lo)
end
return M
