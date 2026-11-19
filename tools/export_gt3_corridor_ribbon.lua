local road=assert(scenetree.findObject('aiRoad'),'Map road not loaded')
local edges={}
local function xyz(p) return {p.x,p.y,p.z} end
for i=0,road:getEdgeCount()-1 do
  edges[#edges+1]={index=i,left=xyz(road:getLeftEdgePosition(i)),middle=xyz(road:getMiddleEdgePosition(i)),right=xyz(road:getRightEdgePosition(i))}
end
local data={schemaVersion=1,level=getCurrentLevelIdentifier(),road='aiRoad',exportedUtc=os.date('!%Y-%m-%dT%H:%M:%SZ'),edges=edges}
jsonWriteFile('/temp/gt3_surface_model/navigation_ribbon.json',data,true)
return jsonEncode({edges=#edges,file='/temp/gt3_surface_model/navigation_ribbon.json'})
