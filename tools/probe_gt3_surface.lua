local out={level=getCurrentLevelIdentifier(),vehicles=be:getObjectCount()}
out.files={upper=FS:fileExists('/levels/Gheo_Nordschleife_2026/main/items.level.json'),lower=FS:fileExists('/levels/gheo_nordschleife_2026/main/items.level.json')}
out.levelFiles=FS:findFiles('/levels/','*',0,false,true)
out.roads=scenetree.findClassObjects('DecalRoad')
out.statics=#scenetree.findClassObjects('TSStatic')
local road=scenetree.findObject('aiRoad')
out.road=road and road:getID()
do
  local p=road and road:getMiddleEdgePosition(2798) or vec3(-1695.15,702,223.05)
  local hit=castRay(p+vec3(0,0,3),p-vec3(0,0,3),true,false)
  out.probe={}
  if hit then
    for k,v in pairs(hit) do
      if type(v)=='number' or type(v)=='string' or type(v)=='boolean' then out.probe[k]=v
      elseif k=='pt' or k=='norm' then out.probe[k]={v.x,v.y,v.z}
      else out.probe[k]=tostring(v) end
    end
  end
  local visible=castRay(p+vec3(0,0,3),p-vec3(0,0,3),true,true)
  out.renderProbe={}
  if visible then
    for k,v in pairs(visible) do
      if type(v)=='number' or type(v)=='string' or type(v)=='boolean' then out.renderProbe[k]=v
      else out.renderProbe[k]=tostring(v) end
    end
  end
end
return jsonEncode(out)
