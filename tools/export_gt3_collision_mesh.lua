local source='/levels/Gheo_Nordschleife_2026/art/shapes/Nords_Colmesh/Nordschleife_Colmesh.dae'
local output='/temp/gt3_surface_model/nordschleife_collision.gltf'
local ok,result=pcall(function() return exportShapeToGltf(source,output,0,'') end)
local scene={}
for _,id in ipairs(scenetree.findClassObjects('TSStatic')) do
  local o=scenetree.findObject(id)
  if o and string.find(string.lower(o.shapeName or ''),'nordschleife_colmesh',1,true) then
    scene[#scene+1]={id=o:getID(),shape=o.shapeName,position=o:getPosition():toTable(),
      scale=o:getScale():toTable(),rotationMatrix=tostring(o:getTransform()),materials=o:getMeshMaterialNames()}
  end
end
jsonWriteFile('/temp/gt3_surface_model/collision_scene.json',{source=source,output=output,ok=ok,result=tostring(result),objects=scene},true)
return jsonEncode({ok=ok,result=tostring(result),output=output,objects=scene})
