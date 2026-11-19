-- Closed-course progress in metres. Shared by the race HUD and traffic gaps.
local M={}
function M.new(nodes)
  local tracker={nodes=nodes,stations={},length=0,cars={}}
  for i,a in ipairs(nodes) do
    tracker.stations[i]=tracker.length
    local b=nodes[i%#nodes+1]
    local dx,dy,dz=b.pos.x-a.pos.x,b.pos.y-a.pos.y,b.pos.z-a.pos.z
    tracker.length=tracker.length+math.sqrt(dx*dx+dy*dy+dz*dz)
  end
  function tracker:update(id,pos)
    local old=self.cars[id]
    local best,index,fraction=math.huge,1,0
    local function check(i)
      local a,b=self.nodes[i].pos,self.nodes[i%#self.nodes+1].pos
      local dx,dy,dz=b.x-a.x,b.y-a.y,b.z-a.z
      local squared=dx*dx+dy*dy+dz*dz
      local t=math.max(0,math.min(1,((pos.x-a.x)*dx+(pos.y-a.y)*dy+(pos.z-a.z)*dz)/math.max(1e-12,squared)))
      local x,y,z=pos.x-a.x-t*dx,pos.y-a.y-t*dy,pos.z-a.z-t*dz
      local distance=x*x+y*y+z*z
      if distance<best then best,index,fraction=distance,i,t end
    end
    if old then for d=-4,12 do check((old.index-1+d)%#self.nodes+1) end end
    if best>1600 then for i=1,#self.nodes do check(i) end end
    local nextS=index==#self.nodes and self.length or self.stations[index+1]
    local station=self.stations[index]+fraction*(nextS-self.stations[index])
    local offset=old and old.offset or (station>self.length*.9 and -self.length or 0)
    local discontinuity=false
    if old then
      local distance=math.sqrt((pos.x-old.x)^2+(pos.y-old.y)^2+(pos.z-old.z)^2)
      if distance>100 then
        -- Recovery/teleport is not evidence of crossing the finish line.
        discontinuity=true
      elseif station-old.station < -self.length*.5 then offset=offset+self.length
      elseif station-old.station > self.length*.5 then offset=offset-self.length end
    end
    local progress=station+offset
    self.cars[id]={index=index,station=station,offset=offset,x=pos.x,y=pos.y,z=pos.z}
    return progress,math.max(1,math.floor(progress/math.max(1,self.length))+1),discontinuity
  end
  return tracker
end
return M
