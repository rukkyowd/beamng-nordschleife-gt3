local source='/levels/Gheo_Nordschleife_2026/art/shapes/Nords_Colmesh/Nordschleife_Colmesh.dae'
local preview=ShapePreview()
preview:setObjectModel(source)
local info=preview:getTSShapeInfo()
jsonWriteFile('/temp/gt3_surface_model/shape_info.json',info,true)
return jsonEncode({details=info and info.details,objects=info and info.objects})
