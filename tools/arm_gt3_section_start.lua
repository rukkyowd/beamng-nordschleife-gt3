-- Arm a stationary solo section start. Timing begins after the car reaches
-- the analysis window. A section capture is never an official lap.
local station,leadGap,blockerOffset,leaderOffset,rollingSpeed,chaserClosingSpeed=...
station=assert(tonumber(station))
local grid=type(leadGap)=='table' and leadGap or nil
if grid then leadGap=nil end
local mission=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
local s=assert(mission.script)
local expected=grid and grid.cars or blockerOffset and 3 or leadGap and 2 or 1
assert(not s.raceActive and #s.aiVehIds==expected,
  'Unexpected staged section roster')
local context=s:loadSurfaceModelContext()
local model=assert(jsonReadFile(mission.missionFolder..'/surface_model.json'))
assert(context.mapVerified and context.sourceHash==model.sourceHashes['line_candidate.json'],'Unverified section map')
assert(station>=0 and station<model.lengthM,'Section start is outside the surveyed route')
local function nearestStation(target)
  local nearest=model.stations[1]
  for _,candidate in ipairs(model.stations) do
    if math.abs(candidate.s-target)<math.abs(nearest.s-target) then nearest=candidate end
  end
  assert(not nearest.junction,'Choose a surveyed road section outside a junction')
  return nearest
end
local row=nearestStation(station)
local leadRow=leadGap and nearestStation(station+leadGap)
local slots
if grid then
  slots={}
  local columns=grid.threeWide and 3 or 2
  local offsets=grid.threeWide and {2.95,0,-2.95} or {1.55,-1.55}
  if grid.threeWideCorner then offsets={2.90,.30,-2.30} end
  for index=1,grid.cars do
    local gridRow=math.ceil(grid.cars/columns)-math.ceil(index/columns)
    local sample=nearestStation(station+gridRow*(grid.gapM or 12))
    local offset=offsets[(index-1)%columns+1]
    if grid.contest then
      local starts={50,50,0,-5}
      local lateralOffsets={0,3.65,-1.70,1.0}
      sample=nearestStation(station+starts[index])
      offset=lateralOffsets[index]
    end
    local center=vec3(sample.preferred)-vec3(sample.center)
    local lateral=center:dot(vec3(sample.left))+offset
    assert(math.min(sample.roadHigh-lateral,lateral-sample.roadLow)>1.5,'Grid body outside the road')
    slots[index]={index=index,station=sample.s,offsetM=offset,row=sample}
  end
end
local position=vec3(row.preferred)
local checkpoint,checkpointDistance
for _, node in ipairs(assert(s.cachedNodes,'Missing mission checkpoints')) do
  local distance=node.pos:squaredDistance(position)
  if not checkpointDistance or distance<checkpointDistance then
    checkpoint,checkpointDistance=node.id,distance
  end
end
assert(checkpoint and checkpointDistance<1600,'No mission checkpoint near the section start')
local path=assert(s:getRaceAiPath(),'Missing native waypoints')
local nodes=map.getMap().nodes
local first,best
local count=path[1]==path[#path] and #path-1 or #path
for i=1,count do
  local node=nodes[path[i]]
  local distance=node and node.pos:squaredDistance(position)
  if distance and (not best or distance<best) then best=distance;first=i end
end
assert(first and best<1600,'No native waypoint near the section start')
local rotated={}
for i=0,count-1 do rotated[#rotated+1]=path[(first+i-1)%count+1] end
rotated[#rotated+1]=rotated[1]
local oldLaunch=s.startRaceLaunch
s.startRaceLaunch=function(self,transition)
  if self.raceActive then return oldLaunch(self,transition) end
  self.getRaceAiPath=function() return rotated end
  oldLaunch(self,transition)
  if self.raceActive and not self.launchError then
    for index,id in ipairs(self.aiVehIds) do
      local slot=slots and slots[index]
      local startRow=slot and slot.row or (index==1 and row or leadRow)
      local car=assert(be:getObjectByID(id))
      -- The governor searches a short window around its previous checkpoint.
      self.lastNode[id]=math.max(0,checkpoint-1)
      local p=vec3(startRow.preferred)
      local offset=slot and slot.offsetM or index==3 and blockerOffset or index==2 and leaderOffset or 0
      if offset~=0 then p=p+vec3(startRow.left)*offset end
      local rotation=quatFromDir(vec3(startRow.preferredTangent),vec3(startRow.up))
      map.safeTeleport(id,p.x,p.y,p.z+.25,rotation.x,rotation.y,rotation.z,rotation.w,true,nil,false,true,false)
      if rollingSpeed then
        local speed=rollingSpeed+(index==1 and (chaserClosingSpeed or 0) or 0)
        local velocity=vec3(startRow.preferredTangent)*speed
        car:applyClusterVelocityScaleAdd(car:getRefNodeId(),0,velocity.x,velocity.y,velocity.z)
      end
    end
  end
end
local layout
if slots then
  layout={}
  for index,slot in ipairs(slots) do layout[index]={station=slot.station,offsetM=slot.offsetM} end
end
return jsonEncode({station=row.s,leadStation=leadRow and leadRow.s,blockerOffsetM=blockerOffset,leaderOffsetM=leaderOffset,rollingSpeedMps=rollingSpeed,
  waypoint=rotated[1],governorCheckpoint=checkpoint,position=row.preferred,gridLayout=layout,
  chaserClosingSpeedMps=chaserClosingSpeed})
