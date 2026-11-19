local id=assert(gameplay_missions_missionManager.getForegroundMissionId())
local m=assert(gameplay_missions_missions.getMissionById(id));local vehicle=assert(be:getObjectByID(m.script.aiVehIds[1]))
vehicle:queueLuaCommand([[
  ai.gt3CommandTrace=ai.gt3CommandTrace or {}
  if not ai.gt3TraceInstalled then
    for _,name in ipairs({'setParameters','setState','setMode','setAggression','driveUsingPath'}) do
      local original=ai[name]
      if original then
        ai[name]=function(value,...)
          local fields={}
          if type(value)=='table' then
            for _,key in ipairs({'mode','aggression','turnForceCoef','lookAheadKv','staticFrictionCoefMult','gt3RaceEnabled','gt3SurfaceLineEnabled','gt3SurfaceForceEnabled','routeSpeed','routeSpeedMode'}) do fields[key]=value[key] end
          else fields.value=value end
          local trace=ai.gt3CommandTrace
          trace[#trace+1]={name=name,time=os.clock(),fields=fields,stack=debug.traceback('',2)}
          if #trace>64 then table.remove(trace,1) end
          return original(value,...)
        end
      end
    end
    ai.gt3TraceInstalled=true
  end
  ai.setParameters({gt3RaceEnabled=true,gt3RoadEdgeClearance=.5,gt3ExitPace=false,gt3CornerPaceGain=1,
    gt3SurfaceLineEnabled=true,gt3SurfaceForceEnabled=true,turnForceCoef=1.9,lookAheadKv=.65,staticFrictionCoefMult=1.08})
  ai.setAggression(1.28)
]])
return jsonEncode({vehicle=vehicle:getID(),trace='armed; mission settings explicitly applied after startup'})
