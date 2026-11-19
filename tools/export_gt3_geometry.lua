-- Run with the game's native MCP run_lua tool. Read-only scene geometry export.
local road=scenetree.findObject('aiRoad')
assert(road,'Nordschleife aiRoad is not loaded')
local edges={}
local function xyz(p) return {p.x,p.y,p.z} end
for i=0,road:getEdgeCount()-1 do
  edges[#edges+1]={index=i,left=xyz(road:getLeftEdgePosition(i)),middle=xyz(road:getMiddleEdgePosition(i)),right=xyz(road:getRightEdgePosition(i))}
end
local data={type='trackGeometry',schemaVersion=1,level=getCurrentLevelIdentifier(),road='aiRoad',
  provenance='live DecalRoad tessellated edge positions; navigation-road boundaries, not surveyed collision barriers',
  exportedUtc=os.date('!%Y-%m-%dT%H:%M:%SZ'),edges=edges}
jsonWriteFile('gt3_nordschleife_geometry_live.json',data,true)
return jsonEncode({file='gt3_nordschleife_geometry_live.json',edgeCount=#edges,level=data.level})
