-- Mirror the manager's normal unpackMod metadata update for an already-unpacked
-- map whose old ZIP is missing. No map assets are moved or removed.
local name='gheo_nordschleife_2026v05112026'
local root='/mods/unpacked/Gheo_Nordschleife_2026V05112026/'
local entry=assert(core_modmanager.getModDB(name),'Map mod entry unavailable')
assert(readFile(root..'levels/Gheo_Nordschleife_2026/main/items.level.json'),'Unpacked map unreadable')
assert(not readFile(entry.fullpath),'Original packed source must be missing before rebinding')
local before=deepcopy(entry)
entry.orgZipFilename=entry.orgZipFilename or entry.fullpath
entry.dirname,entry.filename=path.split(root)
entry.unpackedPath=root;entry.fullpath=root;entry.stat=FS:stat(root)
core_modmanager.activateMod(name)
jsonWriteFile('/temp/gt3_surface_model/mount_repair.json',{before=before,after=deepcopy(entry)},true)
return jsonEncode({fullpath=entry.fullpath,unpackedPath=entry.unpackedPath,active=entry.active})
