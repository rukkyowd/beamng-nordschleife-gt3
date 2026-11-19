-- Automatically load gt3RaceControl extension into Game Engine Lua when mod is loaded
setExtensionUnloadMode('gt3RaceControl', 'manual')
extensions.load('gt3RaceControl')
if extensions.gt3RaceControl then
  extensions.gt3RaceControl.setEnabled(true)
end
