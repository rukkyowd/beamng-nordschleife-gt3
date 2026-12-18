-- The only owner of Dynamic Weather MK integration. Never change terrain physics here.
local M={}
local events={'sunny','lightRain','stormy','rainy','cloudy','sunny'}
local moisture={sunny=0,cloudy=0,lightRain=.31,foggyRain=.45,rainy=.72,stormy=1,foggy=.08}
local function call(obj,key,...)
  if not obj or type(obj[key])~='function' then return end
  local ok,result=pcall(obj[key],...)
  if ok then return result,true end
end
local function bind(w)
  local mk=extensions and extensions.dynamicWeatherMK_weather
  if not mk or mk.unsupported or not mk.setWeatherEvent or not mk.getCurrentWeatherEvent then return false end
  for _,k in ipairs({'setTornadoEnabled','setWindburstEnabled','setSnowy','setMessageEnabled'}) do
    local _,ok=call(mk,k,false)
    if not ok then return false end
  end
  call(mk,'setEventChance',0)
  call(mk,'setWeatherPause',false)
  if not w.started then call(mk,'setWeatherEventInstant','sunny') end
  w.backend='mkdw';w.retry=0
  return true
end
function M.new(config)
  local w={backend='internal',wet={0,0,0},line={0,0,0},hour=config.hour,brightness=1,
    temp=20,event='sunny',nextEvent='',retry=0,lightClock=0,minutes=config.minutes,
    mode=config.weather,step=math.max(60,(config.minutes>0 and config.minutes*60 or 1200)/6)}
  if config.minutes>0 then
    local tod=call(core_environment,'getTimeOfDay')
    if tod then w.original={time=tod.time,play=tod.play,dayScale=tod.dayScale,nightScale=tod.nightScale} end
  end
  if config.weather~='fixed' and extensions then
    w.owned=not extensions.dynamicWeatherMK_weather
    if w.owned then call(extensions,'load','dynamicWeatherMK_weather') end
    bind(w)
  end
  return w
end
function M.refresh(w,loaded)
  if not w or w.mode=='fixed' then return end
  if loaded then bind(w) end
  w.lightClock=0
end
function M.update(w,dt,t)
  w.started=true
  local index=math.min(6,1+math.floor(t/w.step))
  local desired=w.mode=='cycle' and events[index] or w.mode=='fixed' and 'sunny' or w.mode
  w.nextEvent=w.mode=='cycle' and events[index+1] or nil
  w.forecast=w.nextEvent and math.ceil(w.step*index-t) or nil
  local target=moisture[desired] or 0
  w.event=desired
  if w.backend=='mkdw' then
    local mk=extensions.dynamicWeatherMK_weather
    local current=call(mk,'getCurrentWeatherEvent')
    if not mk or mk.unsupported then w.backend='internal'
    else
      w.retry=w.retry-dt
      if current==w.pending then w.pending=nil end
      if desired~=current and w.retry<=0 then
        w.pending=w.pending or desired
        call(mk,'setWeatherEvent',w.pending)
        w.retry=12
      end
      if moisture[current] then w.event=current end
      local objects=call(mk,'getObjs')
      local rain=objects and objects.rain
      w.drops=rain and tonumber(rain.numDrops)
      w.cover=objects and objects.clouds and tonumber(objects.clouds.coverage)
      if w.drops then target=math.min(1,math.max(0,w.drops/2000)) else target=moisture[w.event] or target end
    end
  end
  for i=1,3 do
    local time=target>w.wet[i] and 78+i*9 or 240+i*46
    w.wet[i]=target+(w.wet[i]-target)*math.exp(-dt/time)
    w.line[i]=target+(w.line[i]-target)*math.exp(-dt/(target>w.line[i] and time or time*.64))
  end
  if w.minutes>0 then
    w.hour=(w.hour+dt*24/(60*w.minutes))%24
    local sun=math.sin((w.hour-6)*math.pi/12)
    w.brightness=math.max(.03,math.min(1,.2+sun))
    local ambient=call(core_environment,'getTemperatureK')
    w.temp=ambient and ambient-273.15 or 14+7*math.sin((w.hour-9)*math.pi/12)-w.wet[1]*3
    w.lightClock=w.lightClock-dt
    if w.lightClock<=0 then
      w.lightClock=.5
      if w.original then call(core_environment,'setTimeOfDay',{time=(w.hour/24+.5)%1,play=false}) end
    end
  end
  w.lights=w.brightness<.32 or w.wet[1]>.35
end
function M.close(w)
  if not w then return end
  if w.owned and w.backend=='mkdw' then call(extensions.dynamicWeatherMK_weather,'cleanDisable') end
  if w.original then call(core_environment,'setTimeOfDay',w.original) end
end
return M
