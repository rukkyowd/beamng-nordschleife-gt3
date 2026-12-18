-- Visuals only. No vehicle inputs, timing decisions or collidable props.
local lane=require('gt3/pitLane')
local M={}
local abs,min,max=math.abs,math.min,math.max
local root='/art/shapes/gt3/pitcrew/'
local function fade(t)
  t=min(1,max(0,t))
  return t*t*(3-2*t)
end
local function mark(s,side,h)
  local x,y,z=lane.point(s,side)
  return vec3(x,y,z+h)
end
local function remove(scene)
  for _,item in pairs(scene) do
    pcall(function() item.obj:delete() end)
  end
end
-- Mesh alpha is per name. A repeated rim can cover two flexbodies, so
-- exchange a shared set together and keep one opacity snapshot per name.
local function restoreCorner(c,key)
  local h=c.hiddenCorners and c.hiddenCorners[key]
  if not h then return end
  for name,alpha in pairs(h.saved) do
    pcall(function() h.car:setMeshAlpha(alpha,name,false) end)
  end
  c.hiddenCorners[key]=nil
end
local function restoreAll(c)
  if c.hiddenCorners then
    for k in pairs(c.hiddenCorners) do restoreCorner(c,k) end
  end
  c.cornerMeshes=nil
end

local codes={'fl','fr','rl','rr'}
local function token(s)
  return '_'..tostring(s or ''):lower():gsub('[^%w]','_')..'_'
end
local function identifyMeshes(c)
  local info=core_vehicle_manager.getVehicleData(c.id)
  local data=info and info.vdata or {}
  local map={owners={},count=0}
  for _,parts in ipairs({data.flexbodies or {},data.props or {}}) do
    for _,part in pairs(parts) do
      local mesh=part.mesh
      if type(mesh)=='string' and mesh~='' then
        local n=token(mesh)
        local src=token(part.partOrigin)
        local tags=n..src
        local rubber=tags:find('_tire_') or tags:find('_tyre_')
        local alloy=tags:find('_wheel_') or tags:find('_rim_') or tags:find('_cbr_gt3_18x%d+_')
        if (rubber or alloy) and not (tags:find('hub') or tags:find('arch') or tags:find('well')
          or tags:find('steer') or tags:find('brake') or tags:find('suspension') or tags:find('body')
          or tags:find('caliper') or tags:find('disc') or tags:find('rotor') or tags:find('spare')) then
          local hints=token(part.group)
          if type(part.group)=='table' then
            hints=''
            for k,v in pairs(part.group) do hints=hints..token(type(k)=='string' and k or v) end
          end
          local corner=n:match('_([fr][lr])_') or src:match('_([fr][lr])_')
          local groups=not corner and hints:find('_[fr][lr]_')
          local axle=not corner and not groups and (tags:match('_([fr])_') or
            token(part.partPath):match('_wheel_([fr])_'))
          for _,code in ipairs(codes) do
            if code==corner or (groups and hints:find('_'..code..'_')) or axle==code:sub(1,1) then
              local g=map[code] or {names={}}
              map[code]=g
              if not map.owners[mesh] then map.count=map.count+1
              elseif map.owners[mesh]~=code then map.shared=true end
              map.owners[mesh]=code
              g.names[mesh]=true
              if rubber then g.rubber=true else g.alloy=true end
            end
          end
        end
      end
    end
  end
  if map.shared then
    local all={names=map.owners,rubber=true,alloy=true}
    for _,code in ipairs(codes) do
      local g=map[code]
      if not g or not g.rubber or not g.alloy then all.alloy=false end
    end
    map.set=all
  end
  return map
end

local function prepareMeshes(c,v)
  if c.cornerMeshes or not c.pose.axles then return end
  local ok,result=pcall(identifyMeshes,c)
  c.cornerMeshes=ok and result or {}
  v.wheelMapping={mode=not ok and 'no_vehicle_data' or result.shared and 'shared' or 'individual',
    names=c.cornerMeshes.count or 0}
end

local function hideCorner(c,v,key,code)
  local map=c.cornerMeshes
  local g=map and map[code]
  if not g or not g.rubber or not g.alloy or g.failed or not be or not c.pose.axles then return false end
  c.hiddenCorners=c.hiddenCorners or {}
  if c.hiddenCorners[key] then return true end
  local car=be:getObjectByID(c.id)
  local h={car=car,saved={}}
  c.hiddenCorners[key]=h
  local ok=pcall(function()
    for name in pairs(g.names) do
      local a=car:getMeshAlpha(name)
      assert(type(a)=='number' and a>0)
      h.saved[name]=a
      car:setMeshAlpha(0,name,false)
      assert(car:getMeshAlpha(name)==0)
    end
  end)
  if not ok then
    restoreCorner(c,key)
    g.failed=true
    v.wheelMapping.alphaFailure=true
  end
  return ok
end


function M.clear(ctx)
  for _,c in pairs(ctx.byId) do
    restoreAll(c)
    if c.props then remove(c.props);c.props=nil end
  end
end

local function diagnostic(ctx,c,why,detail)
  log('I','GT3-Pit',string.format('car=%d t=%.3f run=%s value=%s reason=%s',
    c.id,ctx.time,ctx.run,tostring(detail),why))
end

-- A short dashed racing ribbon. The painted footprint surrounds the car,
-- while the inner cross is the actual target for its reference point.
local function paint(ctx,c)
  if not debugDrawer or not ColorF or not vec3 then return end
  local v=c.visit
  local outbound=c.phase=='EXIT' or c.phase=='CLEAR' or c.phase=='BLUE'
  local active=c.phase=='SERVICE' or c.phase=='RELEASE'
  local approach=c.phase=='APPROACH' or c.phase=='LANE'
  if not (active or approach or outbound or c.phase=='STOP_GO') then return end
  local cyan=ColorF(.03,.79,1,.92)
  local green=ColorF(.08,1,.43,.96)
  local amber=ColorF(1,.53,.045,.97)
  local stop=ColorF(1,.09,.04,.98)
  local blue=ColorF(.11,.31,1,.98)
  local traffic=c.phase=='BLUE'
  local box=c.requested and not (v and v.missed) and c.box or nil
  local distance=c.box-c.s
  local aligned=c.pose and lane.inBox(c.s,c.side,c.pose.heading,c.box)
  local color=outbound and (traffic and blue or green) or active and stop or aligned and green or amber
  local function stroke(a,b,r,col)
    if debugDrawer.drawCylinder then debugDrawer:drawCylinder(a,b,r,col)
    else debugDrawer:drawLine(a,b,col) end
  end
  local function bar(s,a,b,r,col)
    stroke(mark(s,a,.10),mark(s,b,.10),r,col)
  end
  if not active and (box or v) then
    local toward=approach and box and box-3.8 or (traffic and 118 or lane.exit)
    local tint=traffic and blue or outbound and green or cyan
    local start=math.ceil((c.s+2)/7)*7
    for at=start,min(toward,c.s+98),7 do
      local l=lane.offset(at,box)
      local tip=mark(at,l,.115)
      local radius=.044+.034*max(0,math.cos(at*.29-ctx.time*4.3))
      for i=-1,1,2 do
        stroke(mark(at-1.15,lane.offset(at-1.15,box)+i*.55,.115),tip,radius,tint)
      end
    end
    if c.s<lane.limitIn and lane.limitIn-c.s<90 then bar(lane.limitIn,-2.45,2.45,.08,amber) end
    if c.s<lane.limitOut and lane.limitOut-c.s<85 then bar(lane.limitOut,-2.4,2.4,.075,green) end
    if traffic then bar(118,-2,2,.085,blue) end
    if c.record.penaltySec>0 and c.s<45 and c.s> -65 then bar(42,-2,2,.09,stop) end
  end
  if not box or distance>160 or distance< -6 then return end
  local light=ColorF(.95,.98,1,.98)
  -- Probe only the static apron. Cache the marked corners for this box.
  local function spot(x,y)
    c.apron=c.apron or {}
    local k=x..'/'..y
    if c.apron[k] then return c.apron[k] end
    local point=mark(box+x,lane.boxSide+y,.027)
    if castRayStatic then
      local ok,d=pcall(castRayStatic,point+vec3(0,0,.55),vec3(0,0,-1),1.14)
      if ok and d and d>.12 and d<1.04 then point.z=point.z+.573-d end
    end
    c.apron[k]=point
    return point
  end
  for i=-1,1,2 do
    stroke(spot(-3.15,i*1.63),spot(3.15,i*1.63),.024,light)
    for j=-1,1,2 do
      local p=spot(3.15*j,i*1.63)
      stroke(p,spot(2.02*j,i*1.63),.041,color)
      stroke(p,spot(3.15*j,i*.77),.041,color)
    end
    stroke(spot(0,i*.65),spot(0,i*1.62),.033,color)
  end
  stroke(spot(3.15,-1.63),spot(3.15,1.63),.035,color)
  if distance>1 then
    for j=1,4 do
      local at=box-3.2-j*1.45
      bar(at,lane.boxSide-.26,lane.boxSide+.26,.052,j==math.floor(ctx.time*4)%4+1 and light or amber)
    end
  end
end

-- Dynamic TSStatic instances follow the simulation clock. Geometry faces
-- +Y in its local frame. All parts are destroyed on exit or session teardown.
local function stage(ctx,c)
  local items=c.props
  local up=vec3(0,0,1)
  local forward=mark(c.box+1,lane.boxSide,0)-mark(c.box-1,lane.boxSide,0)
  forward.z=0
  forward:normalize()
  local left=up:cross(forward)
  local origin=mark(c.box,lane.boxSide,.015)
  local function place(key,shape,p,dir,normal)
    local item=items[key]
    if not item then
      local obj=createObject('TSStatic')
      assert(obj,'cannot create pit model')
      item={obj=obj}
      items[key]=item
      obj:setField('shapeName',0,root..shape..'.dae')
      obj:setField('dynamic',0,'1')
      obj:setField('collisionType',0,'None')
      obj:setField('decalType',0,'None')
      obj:setField('canSave',0,'0')
      obj.canSave=false
      obj:setPosition(p)
      obj:registerObject('sscPit_'..c.id..'_'..key)
      if scenetree and scenetree.MissionGroup then scenetree.MissionGroup:addObject(obj) end
    end
    if item.hidden then item.obj.hidden=false;item.hidden=false;item.x=nil end
    item.used=true
    -- Registered static props can hold a pose for many frames.
    -- Always refresh the first frame after a visibility change.
    local axis=normal or up
    if item.x==p.x and item.y==p.y and item.z==p.z
      and item.dx==dir.x and item.dy==dir.y and item.dz==dir.z
      and item.nx==axis.x and item.ny==axis.y and item.nz==axis.z then return end
    item.x,item.y,item.z=p.x,p.y,p.z
    item.dx,item.dy,item.dz=dir.x,dir.y,dir.z
    item.nx,item.ny,item.nz=axis.x,axis.y,axis.z
    local q=quatFromDir(dir,axis)
    item.obj:setPosRot(p.x,p.y,p.z,q.x,q.y,q.z,q.w)
    if item.obj.updateInstanceRenderData then item.obj:updateInstanceRenderData() end
  end
  -- Local +Y points toward the work. Keep the neck pivot on the
  -- shoulder line as the helmet turns, and the standing boots grounded.
  local function lean(key,shape,p,f,pitch)
    local a,b=math.cos(pitch),math.sin(pitch)
    local front,normal=f*a-up*b,up*a+f*b
    place(key,shape,p,front,normal)
    return front,normal
  end
  local function crew(key,shape,p,f,pitch,yaw,nod)
    local a,b=lean(key,shape,p,f,pitch)
    local look=f*math.cos(yaw)+up:cross(f)*math.sin(yaw)
    lean(key..'Helmet','helmet',p+a*.037+b*.50+look*(.157*math.sin(nod))
      +up*(.157*math.cos(nod)),look,nod)
  end
  for _,item in pairs(items) do item.used=false end
  local v=c.visit
  local distance=c.box-c.s
  local elapsed=v and v.stationarySec or 0
  if c.phase=='SERVICE' and v and v.poseSample then
    elapsed=elapsed+min(.1,max(0,ctx.time-v.poseSample))
  end
  local duration=v and v.tasks and v.tasks.duration or 0
  local released=v and v.releaseSec and ctx.time-v.releaseSec or nil
  local signal=c.phase=='SERVICE' or c.phase=='RELEASE' or (c.phase=='LANE' and distance<9)
  if c.player then
    local height=1.56+1.32*fade((distance-8)/35)
    if released then height=1.56+1.82*fade(released/.85) end
    local head=origin+forward*4.75+up*height
    if released then place('release','release',head,forward)
    elseif signal then place('stop','stop',head,forward)
    else place('board','board',head,forward) end
    if distance<85 then
      local foot=origin+forward*4.85-left*(2.05+.73*fade((elapsed-duration+2.8)/2.5)*(duration>0 and 1 or 0))
      local pivot=foot+up*.94
      local watch=fade((12-distance)/10)
      local check=duration>0 and fade((elapsed-duration+3)/2.2) or 0
      local nod=released and .21*math.sin(math.pi*min(1,released/.65)) or .24*watch*(1-check)
      place('chiefLegs','standing',pivot,-forward)
      crew('chief','marshal',pivot,-forward,.065*watch,-.55*watch+.93*check,nod)
      if released then
        place('checked','checklight',head+up*.41,forward)
      end
      if debugDrawer and debugDrawer.drawCylinder then
        local gray=ColorF(.18,.21,.24,1)
        local mast=foot+up*height
        debugDrawer:drawCylinder(foot,mast,.044,gray)
        debugDrawer:drawCylinder(mast,head+forward*.08,.038,gray)
      end
    end
  end
  if v and v.tasks and c.phase=='SERVICE' then
    local t=v.tasks
    local axles=c.pose.axles
    local at=mark(c.s,c.side,.008)
    local fwd=c.pose.direction or forward
    local line=vec3(fwd.x,fwd.y,0)
    line:normalize()
    local lateral=up:cross(line)
    local rise=math.max(0,math.min(.215,v.jackM or 0))
    -- Where the tyre stood before lift, including the apron cross slope.
    local function corner(axle,side)
      local key=(axle==1 and 'front' or 'rear')..(side==1 and 'L' or 'R')
      local hub=axles and axles.wheels[key] or at+line*(axle*1.37)+lateral*(side*.87)+up*(.338+rise)
      local ground=hub-up*(.338+(v.hubRiseM or rise))
      return key,hub,ground
    end
    if axles then at=axles.at-up*(.338+(v.hubRiseM or rise)) end
    local feet=fade((elapsed-.26)/.58)*(1-fade((elapsed-duration+1)/.68))
    if feet>0 then
      for i=-1,1,2 do for j=-1,1,2 do
        local _,_,base=corner(i,j)
        local mount=base-line*(i*.535)+lateral*(j*.066)
        local key='jack'..i..'_'..j
        place(key,'airjack',mount+up*(.075*(1-feet)),line)
        place(key..'sleeve','collar16',mount+up*(.014+rise),line)
      end end
    end
    -- Two-link arms. The elbow folds out from the chest, while each
    -- wrist remains constrained to its own handle or tyre shoulder.
    local function arm(key,rootPos,hand,bias)
      local delta=hand-rootPos
      local dist=math.sqrt(delta.x^2+delta.y^2+delta.z^2)
      if dist<.01 then return end
      local axis=delta*(1/dist)
      local right=axis:cross(bias)
      right:normalize()
      local bend=right:cross(axis)
      local elbow=rootPos+axis*(dist*.5)+bend*math.sqrt(math.max(0,.30^2-dist*dist*.25))
      local a,b=elbow-rootPos,hand-elbow
      a:normalize();b:normalize()
      place(key..'upper','sleeve16',rootPos,a,right)
      place(key..'fore','glove16',elbow,b,right)
    end
    if elapsed>=t.liftSec then prepareMeshes(c,v) end
    local shared=c.cornerMeshes and c.cornerMeshes.shared
    for axle=-1,1,2 do
      for side=-1,1,2 do
        local key,hub,ground=corner(axle,side)
        local t0=elapsed-(axle==1 and .25 or .62)-(side==1 and .18 or 0)
        local start=(shared and elapsed-.52 or t0)-t.liftSec
        local approach=fade(t0/2.6)*(1-fade((t0-12.75)/2.4))
        local exchange=start>=1.68 and start<5.35
        local hidden=false
        if exchange then
          hidden=hideCorner(c,v,shared and 'set' or key,shared and 'set' or (axle==1 and 'f' or 'r')..(side==1 and 'l' or 'r'))
          v.wheelVisual=v.wheelVisual or {}
          v.wheelVisual[key]=hidden and 'mesh_swap' or 'prop_only'
        else restoreCorner(c,shared and 'set' or key) end
        if approach>0 then
          local reach=lateral*(-side)
          local right=reach:cross(up)
          local back=fade((start-1.08)/.58)*(1-fade((start-5.25)/.55))
          local work=fade((start+.88)/.94)*(1-fade((start-1.08)/.53))
            +fade((start-5.32)/.52)*(1-fade((start-7.17)/.58))
          local weight=math.sin(t0*2.24+side)*.012
          local remove=fade((start-1.68)/.64)
          -- Clear the studs before lowering the take-off. The fresh wheel
          -- leaves the apron before moving inboard to meet the centre lock.
          local roll=fade((start-2.37)/1.21)
          local bring=fade((start-3.54)/.91)
          local seat=fade((start-4.71)/.64)
          local drop=fade((start-2.04)/.33)
          local pick=fade((start-4.40)/.31)
          local entry=1-fade((t0-.18)/2.2)
          local exit=fade((start-5.42)/2.35)
          local oldTravel=-axle*(.83*roll+1.42*exit)
          local newTravel=axle*(.83*(1-bring)+1.42*entry)
          local lift=v.hubRiseM or rise
          local gap=hidden and 0 or .34
          local used=hub-reach*(gap+(.50-gap)*remove)-up*(lift*drop)+line*oldTravel
          local spare=hub-reach*(gap+(.50-gap)*(1-seat))-up*(lift*(1-pick))+line*newTravel
          local function tyre(id,mesh,pos,travel)
            local q=side*travel/.34
            place(key..id,mesh,pos,reach,up*math.cos(q)+line*math.sin(q))
          end
          if start>=1.68 and start<7.8 then tyre('used','takeoff',used,oldTravel) end
          if t0>.18 and start<5.35 then tyre('wheel','slick',spare,newTravel) end
          local switch=fade((start-2.87)/1.08)
          local turn=back*(switch*2-1)*axle
          local knee=ground-reach*(.898+.49*(1-approach)+.115*back)+line*(turn*.175)
          local hip=knee+up*(.38+weight+.035*back)
          local tilt=.17+.21*approach+.10*work+.083*back+weight
          local facing=reach+line*(.53*turn)
          facing:normalize()
          place(key..'base','kneel',knee,facing)
          crew(key..'top','operator',hip,facing,tilt,side*turn*.31,.21+.21*work+.19*back)
          local shoulder=hip+(up*math.cos(tilt)+facing*math.sin(tilt))*.416
          local pulse=.004*math.sin(t0*47)*work
          local tip=hub-reach*(.174+.22*(1-work)+.162*back-pulse)+up*(.056*(1-work)-.29*back)
          local park=fade((start-1.02)/.6)*(1-fade((start-5.2)/.53))
          local rack=ground-reach*.91+line*(axle*.54)+up*.081
          tip=tip*(1-park)+rack*park
          local gun=reach+up*(.09*(1-work))
          gun:normalize()
          local toolUp=gun:cross(right)*math.cos(park*1.57)+right*math.sin(park*1.57)
          place(key..'tool','gunner',tip,gun,toolUp)
          -- Release the old shoulder, then reach for the inward rolling spare.
          -- Keep the hands off the parked gun while crossing between wheels.
          local grip=fade((start-1.28)/.40)*(1-fade((start-5.35)/.46))
          local free=fade((start-2.65)/.41)*(1-fade((start-3.81)/.47))
          if axles and work>.98 then
            v.socketErrorM=v.socketErrorM or {}
            local phase=key..(start<2 and 'Undo' or 'Torque')
            local delta=tip+reach*.174-hub
            local e=math.sqrt(delta.x^2+delta.y^2+delta.z^2)
            v.socketErrorM[phase]=max(v.socketErrorM[phase] or 0,e)
          end
          local tire=used*(1-switch)+spare*switch
          for j=-1,1,2 do
            local rootPos=shoulder+facing:cross(up)*(.206*j)
            local hand=tip-gun*(j==1 and .239 or .132)+right*(.053*j)-up*(j==1 and .07 or .044)
            local rim=tire+right*(.212*j)-reach*.147+up*.19
            local ready=shoulder+facing*.24-up*.19+right*(j*.146)
            rim=rim*(1-free)+ready*free
            hand=hand*(1-grip)+rim*grip
            local d=hand-rootPos
            local len=math.sqrt(d.x^2+d.y^2+d.z^2)
            if len>.596 then hand=rootPos+d*(.596/len) end
            arm(key..j,rootPos,hand,right*(j*.88)-up*.63-reach*.46)
          end
          if debugDrawer and debugDrawer.drawCylinder then
            local startHose=tip-gun*.274-toolUp*.19
            local drop=ground-reach*.81+line*(axle*.49)+up*.022
            local hose=ColorF(.057,.083,.095,1)
            local a=startHose
            for i=1,5 do
              local f=i/5
              local b=startHose*(1-f)^2+(drop-reach*.14)*((1-f)*2*f)+drop*(f*f)
              debugDrawer:drawCylinder(a,b,.013,hose)
              a=b
            end
            debugDrawer:drawCylinder(drop,drop-reach*.66+line*(axle*.21),.013,hose)
          end
        end
      end
    end


    -- Final inspection keeps a technician at the nose through the
    -- checks. Step back before the lollipop signals a clear release.
    local inspection=elapsed-duration+(t.inspectSec or 11)
    if inspection>0 and elapsed<duration-1 then
      local reach=fade(inspection/1.7)*(1-fade((elapsed-duration+3.1)/2.1))
      local pivot=at+line*2.21-lateral*(2.12-1.18*reach)+up*.94
      local look=-line*.8+lateral*.6
      place('inspectionLegs','standing',pivot,look)
      crew('inspection','marshal',pivot,look,.33*reach,.39*math.sin(inspection*1.4),.52*reach)
    end
    local fuelTime=elapsed-t.liftSec-t.tyreSec
    if t.fuelSec>0 and fuelTime> -1 and fuelTime<t.fuelSec+1.6 then
      local progress=fade((fuelTime+1)/1.0)*(1-fade((fuelTime-t.fuelSec)/1.6))
      local boots=at-line*.72-lateral*(1.76+.62*(1-progress))
      local angle=.04+.13*progress
      local hip=boots+up*.94
      place('fuelBoots','standing',hip,lateral)
      crew('fuel','fuel',hip,lateral,angle,-.14*(1-progress),angle+.19)
      if debugDrawer and debugDrawer.drawCylinder then
        local hose=hip+line*.4-lateral*(.07*math.cos(angle)+.563*math.sin(angle))
          +up*(.07*math.sin(angle)-.563*math.cos(angle))
        local bend=boots+line*.73-lateral*.48+up*.025
        local tail=at-lateral*4.1+up*.06
        local prev=hose
        local color=ColorF(.08,.1,.13,1)
        for i=1,7 do
          local u=i/7
          local nextPoint=hose*((1-u)^3)+bend*(3*u*((1-u)^2))
            +(tail+line*.36)*(3*u*u*(1-u))+tail*(u^3)
          debugDrawer:drawCylinder(prev,nextPoint,.047,color)
          prev=nextPoint
        end
      end
    end
  end
  for _,item in pairs(items) do
    if not item.used and not item.hidden then item.obj.hidden=true;item.hidden=true end
  end
end

-- Probe once per session. A TSStatic can register with missing materials.
-- Keep the board, signalling and lane paint usable even on an asset error.
local function bindMaterials()
  local file=root..'ssc_pit.materials.json'
  loadJsonMaterialsFile(file)
  if not (scenetree and scenetree.findObject and jsonReadFile) then return 'unchecked' end
  local count,missing=0,{}
  for key,material in pairs(jsonReadFile(file)) do
    local obj=scenetree.findObject(key)
    local path=material.Stages[1].baseColorMap
    local map=obj and obj:getField('baseColorMap',0)
    if not map or map=='' or not map:find(key,1,true) or (FS and not FS:fileExists(path)) then
      missing[#missing+1]=key
    end
    count=count+1
  end
  if count==0 or #missing>0 then return 'missing='..table.concat(missing,',') end
  return 'mapped='..count
end

local function render(ctx)
  local player=ctx.player
  local camera
  if player and player.pose and (player.requested or player.visit) and not ctx.noPaint then
    local ok,err=pcall(paint,ctx,player)
    if not ok then ctx.noPaint=true;diagnostic(ctx,player,'paint_unavailable',err) end
  end
  if not createObject or not quatFromDir or not vec3 then return end
  for _,c in pairs(ctx.byId) do
    local v=c.visit
    local show=v and c.requested and c.pose and not v.missed and not v.interrupted
      and (c.phase=='LANE' or c.phase=='SERVICE' or c.phase=='RELEASE'
        or (v.releaseSec and ctx.time-v.releaseSec<2 and c.s<c.box+6))
    if show then
      if not c.player and c.phase=='SERVICE' and not camera and getCameraPosition then
        camera=getCameraPosition()
      end
      show=(c.player and c.box-c.s<155) or (c.phase=='SERVICE' and camera
        and camera:squaredDistance(mark(c.box,lane.boxSide,0))<65*65)
    end
    if show and not ctx.noModels then
      if not ctx.materials then
        ctx.materials=true
        local ok,result=pcall(bindMaterials)
        diagnostic(ctx,c,'material_check',ok and result or 'loader_error='..tostring(result))
      end
      if not c.props then c.props={} end
      if c.phase~='SERVICE' then restoreAll(c) end
      stage(ctx,c)
      if not v.visualsStarted then
        v.visualsStarted=true
        diagnostic(ctx,c,'box_models_started',c.number)
      end
      if c.phase=='SERVICE' and not v.crewStarted and v.stationarySec>1.2 then
        v.crewStarted=true
        diagnostic(ctx,c,'crew_animation',v.stationarySec)
      end
    elseif c.props then
      restoreAll(c)
      remove(c.props)
      c.props=nil
    end
  end
end

function M.update(ctx)
  -- Keep graphics errors isolated from actual service and car controls.
  local ok,err=pcall(render,ctx)
  if not ok and not ctx.noModels then
    ctx.noModels=true
    M.clear(ctx)
    if ctx.player then diagnostic(ctx,ctx.player,'models_unavailable',err) end
  end
end
return M
