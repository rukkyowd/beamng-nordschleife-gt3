-- Vehicle-side measurements and reversible race modifiers. No per-frame GE polling.
local M={}
local min,max=math.min,math.max
local function number(x)
  return type(x)=='number' and x==x and math.abs(x)<1e8 and x or 0
end
local function tyres()
  local k=extensions and rawget(extensions,'luukstyrethermalsandwear')
  if not k or not k.forzaRewindCaptureState then return end
  local ok,snap=pcall(k.forzaRewindCaptureState)
  if not ok or type(snap)~='table' then return end
  local temp,n=0,0
  for _,t in pairs(snap.tyreData or {}) do
    if type(t.temp)=='table' then for _,val in pairs(t.temp) do
      if type(val)=='number' then temp=temp+number(val);n=n+1 end
    end end
  end
  return n>0 and temp/n or nil
end
local function grip(factor)
  if not obj.setNodeFrictionSlidingCoefs or math.abs(factor-(M.factor or 1))<.004 and factor~=1 then return end
  if factor==1 and not M.factor then return end
  for index,w in pairs(wheels.wheels or {}) do
    if not w.isBroken and not w.isTireDeflated then
      local tire=v.data.wheels and v.data.wheels[w.wheelID or index]
      for _,id in pairs(w.treadNodes or (tire and tire.treadNodes) or {}) do
        local node=v.data.nodes[id]
        if node and type(node.frictionCoef)=='number' then
          obj:setNodeFrictionSlidingCoefs(id,node.frictionCoef*factor,(node.slidingFrictionCoef or node.frictionCoef)*factor)
        end
      end
    end
  end
  M.factor=factor~=1 and factor or nil
end
local function power(scale)
  if scale==1 and not M.engine then return end
  local e=powertrain.getDevice('mainEngine')
  if not e or not e.outputTorqueState then return end
  if not M.engine or e~=M.engine or e.outputTorqueState~=M.applied then
    M.base=e.outputTorqueState
  end
  M.engine=e
  M.applied=M.base*scale
  e.outputTorqueState=M.applied
  if scale==1 then M.engine=nil end
end
function M.clear()
  if ai then ai.gt3Weekend=nil end
  grip(1);power(1)
  if M.light~=nil and electrics.setLightsState then electrics.setLightsState(M.light) end
  M.token,M.light,M.lastTemp,M.factor,M.temp=nil,nil,nil,nil,nil
end
function M.sample(token,q)
  if token~=M.token then M.clear();M.token=token end
  local e=electrics.values
  if ai then ai.gt3Weekend=q end
  if q.autoLight and electrics.setLightsState then
    M.light=M.light or e.lights_state or 0
    local target=q.lights and 2 or M.light
    if e.lights_state~=target then electrics.setLightsState(target) end
  end
  if q.t>= (M.lastTemp or 0) then M.lastTemp=q.t+2;M.temp=tyres() end
  local groups=beamstate.brokenBreakGroups or {}
  local aero=groups.spoiler_L or groups.spoiler_R or groups.spoiler_trunk_L or groups.spoiler_trunk_R
  local engine=powertrain.getDevice('mainEngine')
  local gear=powertrain.getDevice('gearbox')
  local reply={t=q.t,gas=number(e.throttle),brake=number(e.brake),steer=number(e.steering_input or e.steering),
    gear=number(e.gearIndex),temp=M.temp,lights=number(e.lights_state),impact=number(beamstate.damage),
    aero=aero and .65 or nil,engine=engine and engine.isBroken and 1 or nil,
    gearbox=gear and gear.isBroken and 1 or nil}
  obj:queueGameEngineLua(string.format("if extensions.gt3SessionFlow then extensions.gt3SessionFlow.weekendReply(%d,%d,%s) end",
    token,obj:getID(),serialize(reply)))
  grip(q.grip)
  power(q.power)
end
return M
