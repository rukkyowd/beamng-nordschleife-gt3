-- Learn pedal response separately from the tyre-force braking budget.
-- A tyre acceleration budget is not acceleration per unit of brake input.
local M={}
local abs,min,max=math.abs,math.min,math.max
function M.reset()
  M.previous=nil;M.steady=0;M.samples={};M.age=math.huge;M.time=0
end
M.reset()
function M.loadedWheels(wheelData)
  local count=0
  for _,wheel in pairs(wheelData or {}) do
    if not wheel.isBroken and (wheel.downForceRaw or 0)>100 then count=count+1 end
  end
  return count
end
function M.observe(reading)
  local previous=M.previous
  M.previous=reading
  local dt=(previous and reading.time and previous.time) and reading.time-previous.time or (reading.dt or 0)
  M.time=M.time+max(0,dt)
  M.age=M.age+max(0,dt)
  if not previous or dt<=0 or dt>.1 then M.steady=0;return end
  local valid=reading.speed>15 and reading.brake>=.12 and reading.brake<=.7
    and abs(reading.brake-previous.brake)<.05
    and reading.throttle<.01 and previous.throttle<.01
    and reading.parkingBrake<.01 and previous.parkingBrake<.01
    and reading.gear==previous.gear
    and reading.loadedWheels==4 and previous.loadedWheels==4
    and abs(reading.slip)<3 and abs(previous.slip)<3
    and type(reading.lateralG)=='number' and abs(reading.lateralG)<.6
    and type(previous.lateralG)=='number' and abs(previous.lateralG)<.6
  M.steady=valid and M.steady+dt or 0
  if M.steady<.2 then return end
  local acceleration=(reading.speed-previous.speed)/dt
  local force=reading.grade-acceleration-reading.resistance
  local gain=force/reading.brake
  -- Reject discontinuities and outside-domain transients rather than
  -- learning optimistic authority from a landing, ABS lock, or a reset.
  if force<1 or force>18 or gain<5 or gain>40 then return end
  M.samples[#M.samples+1]={gain=gain,speed=reading.speed,grip=reading.grip,time=M.time}
  if #M.samples>25 then table.remove(M.samples,1) end
  M.age=0
end
function M.pedal(required,budget,speed,grip)
  -- Keep the established stronger command for urgent braking. Learning only
  -- shapes ordinary approach braking, never the engagement point/ceilings.
  if required<=0 or required>=budget*.9 or M.age>10 then return nil end
  local gains={}
  for _,sample in ipairs(M.samples) do
    if M.time-sample.time<=10 and abs(sample.speed-speed)<=max(5,speed*.2)
      and abs(sample.grip-grip)<=max(.03,grip*.05) then
      gains[#gains+1]=sample.gain
    end
  end
  if #gains<5 then return nil end
  table.sort(gains)
  local gain=gains[max(1,math.floor(#gains*.1))]*.75
  -- Bound the change to half the original command and reserve 25% of the
  -- screened low-quantile gain against load/thermal/actuator variation.
  gain=min(budget*2,max(budget,gain))
  return min(1,required/gain),gain
end
return M
