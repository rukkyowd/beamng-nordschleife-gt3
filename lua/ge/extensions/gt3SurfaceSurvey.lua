-- Stationary map survey. Does not issue vehicle controls or alter scene geometry.
local M={}
local job
local function xyz(p) return {p.x,p.y,p.z} end
local function status()
  return job and {state=job.state,nextStation=job.next,total=#job.input,output=job.output,error=job.error} or {state='idle'}
end
local function finish(state,reason)
  if job.file then job.file:flush();job.file:close();job.file=nil end
  job.state=state;job.error=reason
end
function M.start(inputPath,outputPath)
  assert(not job or job.state~='running','Survey already running; poll its status')
  -- Map-agnostic: pin whatever level the survey starts on; a later map change fails the job.
  local input=assert(jsonReadFile(inputPath),'Survey input unavailable')
  local file=assert(io.open(outputPath,'w'),'Cannot create survey output')
  job={state='running',input=input,next=1,file=file,output=outputPath,level=getCurrentLevelIdentifier()}
  file:write(jsonEncode({type='meta',schemaVersion=1,utc=os.date('!%Y-%m-%dT%H:%M:%SZ'),
    input=inputPath,level=job.level,heightsM={.25,.6,1.1},reachM=20,
    source='GE collision castRay; lateral rays follow local collision-surface bank'})..'\n')
  return status()
end
local function sample(row)
  local p=vec3(row.posXYZ);local up=vec3(row.normalXYZ)
  local tangent=vec3(row.tangentXYZ);local left=up:cross(tangent):normalized()
  local out={type='sample',stationM=row.stationM,posXYZ=row.posXYZ,leftDirectionXYZ=xyz(left),hits={}}
  for _,side in ipairs({-1,1}) do
    for _,height in ipairs({.25,.6,1.1}) do
      local origin=p+up*height
      local hit=castRay(origin,origin+left*(20*side),true,false)
      if hit then
        local object=hit.obj
        local entry={side=side,heightM=height,distanceM=hit.dist,posXYZ=xyz(hit.pt),normalXYZ=xyz(hit.norm),
          verticalObstacle=math.abs(hit.norm.z)<.65}
        if object then
          entry.objectId=object:getID();entry.objectClass=object:getClassName()
          entry.shape=object.shapeName
        end
        out.hits[#out.hits+1]=entry
      end
    end
  end
  return out
end
function M.onUpdate()
  if not job or job.state~='running' then return end
  if getCurrentLevelIdentifier()~=job.level then finish('failed','Map changed');return end
  -- Bounded work per rendered frame, independent of paused physics.
  for _=1,12 do
    local row=job.input[job.next]
    if not row then finish('complete');return end
    local ok,value=pcall(sample,row)
    if not ok then finish('failed',tostring(value));return end
    job.file:write(jsonEncode(value)..'\n');job.next=job.next+1
    if job.next%120==0 then job.file:flush() end
  end
end
function M.onExtensionUnloaded() if job and job.state=='running' then finish('stopped','Extension unloaded') end end
M.status=status
return M
