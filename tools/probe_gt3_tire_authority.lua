local id=assert(gameplay_missions_missionManager.getForegroundMissionId())
local m=assert(gameplay_missions_missions.getMissionById(id));local v=assert(be:getObjectByID(m.script.aiVehIds[1]))
v:queueLuaCommand([[
 local out={vehicle=obj:getID(),rawStaticFriction=obj:getStaticFrictionCoef(),extensions={}}
 for name,module in pairs(extensions) do
  if type(module)=='table' and module._gripRefresh then
   local item={name=name,applied=module._gripRefresh.applied,targets=module._gripRefresh.targets}
   if module.forzaRewindCaptureState then
    local ok,state=pcall(module.forzaRewindCaptureState)
    if ok and state then
     item.tyres={}
     for wheelId,data in pairs(state.tyreData or {}) do
      item.tyres[tostring(wheelId)]={profile=data.tyre_profile,working_temp=data.working_temp,wear=data.condition,
       tread_inner=data.tread_field and data.tread_field[3],tread_center=data.tread_field and data.tread_field[2]}
     end
    end
   end
   out.extensions[#out.extensions+1]=item
  end
 end
 obj:queueGameEngineLua('_gt3TireAuthority='..serialize(out))
]])
return jsonEncode(_gt3TireAuthority or {pending=true})
