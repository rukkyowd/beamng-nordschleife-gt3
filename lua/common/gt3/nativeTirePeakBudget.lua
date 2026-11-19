-- Candidate sustained peak budget from KTS's supported snapshot. This is NOT
-- the instantaneous applied thermal-sensitivity factor: KTS can increase that
-- factor to compensate for the native dry slip curve. No tyre state is written.
local M={}
local cachedSnapshot,cacheAge,cacheOwner=nil,math.huge,nil
local function valid(x)return type(x)=='number' and x==x and x>0 and x<=2 end
function M.fromSnapshot(snapshot,applied)
  local info={available=false,source='kts_schema2_model_curve_peak_base',wheels={}}
  if type(snapshot)~='table' or snapshot.schema~=2 or type(snapshot.tyreGripTable)~='table'
      or type(snapshot.wheelFlashGripState)~='table' then info.reason='snapshot_contract';return nil,info end
  local budgets={};local count=0;local minimum,minimumApplied=math.huge,math.huge
  for id,value in pairs(applied or {})do
    if not valid(value) then info.reason='invalid_applied';return nil,info end
    local target=snapshot.tyreGripTable[id];local state=snapshot.wheelFlashGripState[id]
    if not valid(target) or target>=1.999999 or type(state)~='table' then
      info.reason='missing_or_clamped_target';return nil,info
    end
    local mechanical=state.gripMultiplier
    local budget,peak,source=value,value,'direct_applied_no_model_curve'
    if state.modelCurveEnabled then
      if state.modelCurveProfile~='race' or state.rallyNativeTerrainHandoff or not valid(mechanical) then
        info.reason='unsupported_model_curve';return nil,info
      end
      -- The source composes target = slow thermal/wear/base * mechanical
      -- slip-curve compensation. Removing that compensation retains cold,
      -- wear, compound, user baseline uplift and direct surface-heat effects.
      peak=target/mechanical
      if not valid(peak) then info.reason='invalid_peak_base';return nil,info end
      -- Never suppress a fresh observed grip reduction while using the cache.
      budget=math.min(value,peak);source='model_curve_compensation_removed'
    end
    budgets[id]=budget;minimum=math.min(minimum,budget);minimumApplied=math.min(minimumApplied,value);count=count+1
    info.wheels["wheel_"..tostring(id)]={wheelId=id,applied=value,target=target,mechanicalMultiplier=mechanical,
      peakBaseMultiplier=peak,budgetMultiplier=budget,source=source}
  end
  if count<4 then info.reason='incomplete_wheels';return nil,info end
  info.available=true;info.reason='snapshot_peak_base';info.minimumBudgetMultiplier=minimum
  info.minimumAppliedMultiplier=minimumApplied;info.wheelCount=count
  return budgets,info
end
-- Snapshot extraction is relatively expensive; fresh applied losses are still
-- read every frame. Expired/unsupported snapshots explicitly fall back.
function M.select(thermals,enabled,dt)
  local applied=thermals and thermals._gripRefresh and thermals._gripRefresh.applied
  if not enabled then cachedSnapshot=nil;cacheAge=math.huge;cacheOwner=nil;return applied,{available=false,reason='disabled'} end
  cacheAge=cacheAge+math.max(0,dt or 0)
  if cacheOwner~=thermals or cacheAge>=1 then
    cachedSnapshot=nil;cacheOwner=thermals;cacheAge=0
    if thermals and type(thermals.forzaRewindCaptureState)=='function' then
      local ok,snapshot=pcall(thermals.forzaRewindCaptureState)
      if ok then cachedSnapshot=snapshot end
    end
  end
  local selected,info=M.fromSnapshot(cachedSnapshot,applied)
  info.snapshotAgeSeconds=cacheAge
  return selected or applied,info
end
return M
