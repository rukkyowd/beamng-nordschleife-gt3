-- Native waypoint racing enables lap looping only for an explicitly closed list.
local M={}
function M.closed(path)
  if type(path)~='table' or #path<2 then return nil end
  local result={}
  for i=1,#path do result[i]=path[i] end
  if result[#result]~=result[1] then result[#result+1]=result[1] end
  return result
end
return M
