-- Read-only static collision check at the verified opening contact location.
local profile=assert(jsonReadFile('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json'))
local out={level=getCurrentLevelIdentifier(),reference='preferred front trajectory',samples={}}
for _,s in ipairs(profile.stations) do
  if s.s>=280 and s.s<=355 then
    local p=vec3(s.preferred);local up=vec3(s.up)
    local left=up:cross(vec3(s.preferredDerivative)):normalized()
    local sample={stationM=s.s,posXYZ=s.preferred,hits={}}
    for _,height in ipairs({.08,.15,.25,.6,1.1}) do
      for _,side in ipairs({-1,1}) do
        local origin=p+up*height
        local hit=castRay(origin,origin+left*(12*side),true,false)
        if hit then
          sample.hits[#sample.hits+1]={side=side,heightM=height,distanceM=hit.dist,
            posXYZ={hit.pt.x,hit.pt.y,hit.pt.z},normalXYZ={hit.norm.x,hit.norm.y,hit.norm.z},
            verticalObstacle=math.abs(hit.norm.z)<.65,
            shape=hit.obj and hit.obj.shapeName or nil}
        end
      end
    end
    out.samples[#out.samples+1]=sample
  end
end
return jsonEncode(out)
