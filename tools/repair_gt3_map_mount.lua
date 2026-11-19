-- Rebind the missing packed-map mount to its existing unpacked directory.
-- No map files or mod DB are changed.
local root='/mods/unpacked/Gheo_Nordschleife_2026V05112026/'
local entry='levels/Gheo_Nordschleife_2026/main/items.level.json'
assert(readFile(root..entry),'Existing unpacked map must be readable before changing the mount')
local old='/mods/Gheo_Nordschleife_2026V05112026.zip'
local out={oldMounted=FS:isMounted(old),unpackedMounted=FS:isMounted(root)}
if out.oldMounted then out.unmounted=FS:unmount(old) end
out.mounted=FS:mount(root)
local content=readFile('/levels/Gheo_Nordschleife_2026/main/items.level.json')
out.entryBytes=content and #content
assert(content,'Map entry still unreadable after rebind')
return jsonEncode(out)
