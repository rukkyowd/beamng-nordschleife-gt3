local paths={'/levels/gheo_nordschleife_2026/main/items.level.json','/levels/Gheo_Nordschleife_2026/main/items.level.json','/levels/gheo_nordschleife_2026/art/shapes/Nordschleife/main.materials.json'}
local out={}
for _,p in ipairs(paths) do
  local content=readFile(p)
  local ok,value=pcall(function() return FS:getFileRealPath(p) end)
  out[#out+1]={path=p,exists=FS:fileExists(p),length=content and #content,real=ok and value or nil}
end
return jsonEncode(out)
