-- Small feasible improvements to the native future line before speed planning.
-- No target steering displacement, speed floor, or road-width enlargement.
local M={}
local function curvature(a,b,c)
  local ax,ay=b.x-a.x,b.y-a.y;local bx,by=c.x-b.x,c.y-b.y
  local ab=math.sqrt(ax*ax+ay*ay);local bc=math.sqrt(bx*bx+by*by)
  local ac=math.sqrt((c.x-a.x)^2+(c.y-a.y)^2)
  return 2*math.abs(ax*by-ay*bx)/math.max(1e-9,ab*bc*ac)
end
local function cost(plan,i,candidate)
  local sum,peak=0,0
  for j=i-1,i+1 do
    local a,b,c=plan[j-1].pos,plan[j].pos,plan[j+1].pos
    if j-1==i then a=candidate elseif j==i then b=candidate elseif j+1==i then c=candidate end
    local k=curvature(a,b,c);sum=sum+k*k;peak=math.max(peak,k)
  end
  return sum,peak
end
function M.optimize(plan,ego,parameters,dt)
  plan.gt3LineOptimizationCount=0
  plan.gt3LineModelEnabled=parameters.gt3LineModelEnabled==true
  if not plan.gt3LineModelEnabled then return 0 end
  if not parameters.gt3RaceEnabled or not plan.planCount or plan.planCount<6 then return 0 end
  if (plan.trafficMinProjSpeed and plan.trafficMinProjSpeed<ego.speed) or math.abs(plan.offset or 0)>.05 then return 0 end
  if ego.speed<10 or math.abs(ego.rightVec:dot(ego.vel))>ego.speed*.05 then return 0 end
  local walked=0;local count=0
  local step=math.min(.02,math.max(0,dt)*.25)
  for i=3,plan.planCount-2 do
    walked=walked+(plan[i-1].length or 0)
    local n=plan[i]
    -- Preserve the near-field steering geometry; optimize only the future line.
    if walked>ego.speed*.8+10 and n.posOrig and n.normal and n.halfWidth then
      local normal=n.normal
      local norm=normal.x*normal.x+normal.y*normal.y+normal.z*normal.z
      if math.abs(norm-1)<.01 then
        local offset=(n.pos.x-n.posOrig.x)*normal.x+(n.pos.y-n.posOrig.y)*normal.y+(n.pos.z-n.posOrig.z)*normal.z
        local usable=math.max(0,n.halfWidth-(ego.width or 2)*.5-(parameters.gt3RoadEdgeClearance or .5))
        local low=math.max(-usable,(n.laneLimLeft or -math.huge)+(ego.width or 2)*.4)
        local high=math.min(usable,(n.laneLimRight or math.huge)-(ego.width or 2)*.4)
        if offset>=low and offset<=high then
          local original,peak=cost(plan,i,n.pos);local best,delta=original,0
          for _,d in ipairs({-step,step}) do
            if offset+d>=low and offset+d<=high then
              local p={x=n.pos.x+normal.x*d,y=n.pos.y+normal.y*d,z=n.pos.z+normal.z*d}
              local value,newPeak=cost(plan,i,p)
              if value<best-1e-12 and newPeak<=peak+1e-9 then best,delta=value,d end
            end
          end
          if delta~=0 then
            n.pos.x=n.pos.x+normal.x*delta;n.pos.y=n.pos.y+normal.y*delta;n.pos.z=n.pos.z+normal.z*delta
            n.lateralXnorm=offset+delta;count=count+1
          end
        end
      end
    end
  end
  if count>0 then
    for i=2,plan.planCount do
      local n=plan[i];n.vec:setSub2(plan[i-1].pos,n.pos);n.vec.z=0
      n.dirVec:setScaled2(n.vec,1/n.vec:lengthGuarded())
    end
  end
  plan.gt3LineOptimizationCount=count
  return count
end
M.curvature=curvature
return M
