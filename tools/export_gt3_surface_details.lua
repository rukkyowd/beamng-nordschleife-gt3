local source='/levels/Gheo_Nordschleife_2026/art/shapes/Nords_Colmesh/Nordschleife_Colmesh.dae'
local preview=ShapePreview();preview:setObjectModel(source)
local info=preview:getTSShapeInfo()
local outputs={}
for i,detail in ipairs(info.details) do
  local output=string.format('/temp/gt3_surface_model/collision_%02d.gltf',i-1)
  local ok,value=pcall(function() return exportShapeToGltf(source,output,i-1,'') end)
  outputs[#outputs+1]={detail=detail,output=output,ok=ok,result=tostring(value)}
end
jsonWriteFile('/temp/gt3_surface_model/exports.json',{source=source,exports=outputs},true)
return jsonEncode(outputs)
