local id=assert(gameplay_missions_missionManager.getForegroundMissionId())
assert(id=='gheo_nordschleife_2026/aiRace/001-Scintilla')
local mission=assert(gameplay_missions_missions.getMissionById(id))
assert(not mission.script.raceActive,'Race already active')
local ui=assert(mission.mgr.modules.ui)
for _,button in ipairs(ui.uiLayout.buttons or {}) do
  if button.label=='ui.scenarios.start.start' then
    ui:onMissionScreenButtonClicked({funId=button.funId,mgrId=button.mgrId})
    return 'Started observed GT3 mission button'
  end
end
error('Start button unavailable')
