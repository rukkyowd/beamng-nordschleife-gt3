local vehicle=assert(be:getPlayerVehicle(0),'No player vehicle')
assert(vehicle:getJBeamFilename()=='scintilla','Expected Scintilla')
local data=assert(core_vehicle_manager.getVehicleData(vehicle:getID()))
local mass=0
for _,node in pairs(data.vdata.nodes or {}) do mass=mass+(node.nodeWeight or 0) end
local result={vehicleModel=vehicle:getJBeamFilename(),vehicleConfig=vehicle:getField('partConfig',''),
  widthM=vehicle:getInitialWidth(),lengthM=vehicle:getInitialLength(),heightM=vehicle:getInitialHeight(),
  nodeMassKg=mass,source='fresh spawned Scintilla GT3 engine initial dimensions and summed loaded node weights'}
jsonWriteFile('/temp/gt3_surface_model/vehicle_dimensions.json',result,true)
return jsonEncode(result)
