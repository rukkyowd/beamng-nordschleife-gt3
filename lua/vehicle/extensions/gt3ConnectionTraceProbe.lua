-- Read-only bounded trace of our native planner. No callbacks are replaced,
-- and no driving parameters, AI state, physics or vehicle inputs are written.
local M={}
local startTime,endTime,rows,lastSample,lastWrite=math.huge,-1,{},-1,-1
local function upvalue(fn,key)
  if type(fn)~='function' then return nil end
  for i=1,100 do local name,value=debug.getupvalue(fn,i);if not name then break end;if name==key then return value end end
end
local function xyz(p) return p and {p.x or p[1],p.y or p[2],p.z or p[3]} end
local function flush()
  jsonWriteFile('/gt3_connection_trace_'..obj:getID()..'.json',
    {vehicleId=obj:getID(),startTime=startTime,endTime=endTime,rows=rows,readOnly=true},true)
end
function M.start(first,last)
  startTime=first;endTime=last;rows={};lastSample=-1;lastWrite=-1
end
function M.updateGFX()
  local extension=extensions.gt3FullTelemetry
  local state=extension and upvalue(extension.onPhysicsStep,'state')
  local t=state and state.time
  if not t or t<startTime or t>endTime or t-lastSample<.1 then return end
  lastSample=t
  local route=upvalue(ai.getFullTelemetryState,'currentRoute')
  local ego=upvalue(ai.getFullTelemetryState,'ego')
  local plan=route and route.plan
  if not plan or not ego then return end
  local row={time=t,front=xyz(obj:getFrontPosition()),egoPosition=xyz(ego.pos),
    direction=xyz(ego.dirVec),velocity=xyz(ego.vel),frontVelocity=xyz(ego.gt3FrontVelocity),
    speed=ego.speed,egoSeg=plan.egoSeg,egoXnormOnSeg=plan.egoXnormOnSeg,
    targetSeg=plan.targetSeg,targetPos=xyz(plan.targetPos),targetSpeed=plan.targetSpeed,
    connectionLength=plan.gt3SurfaceConnectionLength,connectionFeasible=plan.gt3SurfaceConnectionFeasible,
    connectionClearance=plan.gt3SurfaceConnectionClearance,connectionOffset=plan.gt3SurfaceConnectionOffset,
    connectionSlope=plan.gt3SurfaceConnectionSlope,joinFraction=plan.gt3SurfaceJoinFraction,points={}}
  row.forceChecked=plan.gt3SurfaceConnectionForceChecked
  row.forceFeasible=plan.gt3SurfaceConnectionForceFeasible
  row.forceUtilization=plan.gt3SurfaceConnectionForceUtilization
  row.recoveryFeasible=plan.gt3SurfaceConnectionRecoveryFeasible
  row.marginRecoveryM=plan.gt3SurfaceConnectionMarginRecoveryM
  row.egoAnchored=plan.gt3SurfaceConnectionEgoAnchored
  for i=1,math.min(plan.planCount,20) do
    local n=plan[i];local f=n.gt3SurfaceForce;local s=n.gt3SurfaceSample
    row.points[#row.points+1]={index=i,pathIndex=n.pathidx,pos=xyz(n.pos),posOrig=xyz(n.posOrig),
      station=s and s.s,preferred=s and xyz(s.preferred),tangent=s and xyz(s.tangent),
      connection=n.gt3ConnectionActive,clipped=n.gt3SurfaceClipped,blend=n.gt3SurfaceBlend,
      forceGeometry=n.gt3SurfaceForceGeometry,speed=n.speed,ceiling=n.gt3SurfaceCeiling,length=n.length,
      rawCrestCurvature=n.gt3KzRaw,rawCrestCapSq=n.gt3CrestCapSq,
      force=f and {kL=f.kL,kN=f.kN,up=xyz(f.up),lateral=xyz(f.lateral),
        conditionScale=f.conditionScale,frictionMult=f.frictionMult,gripReserve=f.gripReserve}}
  end
  rows[#rows+1]=row
  if t-lastWrite>=1 then lastWrite=t;flush() end
end
function M.onExtensionUnloaded() if #rows>0 then flush() end end
return M
