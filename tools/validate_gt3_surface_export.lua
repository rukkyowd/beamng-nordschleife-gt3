local input=assert(jsonReadFile('/temp/gt3_surface_model/validation_input.json'))
local rows={};local misses=0;local maxError=0
for _,row in ipairs(input) do
  local p=vec3(row.posXYZ)
  local hit=castRay(p+vec3(0,0,1),p-vec3(0,0,1),true,false)
  local result={posXYZ=row.posXYZ,material=row.material}
  if hit then
    result.errorZ=hit.pt.z-p.z;result.normalXYZ={hit.norm.x,hit.norm.y,hit.norm.z}
    result.objectId=hit.obj and hit.obj:getID();maxError=math.max(maxError,math.abs(result.errorZ))
  else result.missing=true;misses=misses+1 end
  rows[#rows+1]=result
end
local result={samples=#rows,misses=misses,maxHeightErrorM=maxError,rows=rows}
jsonWriteFile('/temp/gt3_surface_model/export_validation.json',result,true)
return jsonEncode({samples=#rows,misses=misses,maxHeightErrorM=maxError})
