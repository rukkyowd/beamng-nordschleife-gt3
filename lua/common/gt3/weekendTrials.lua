-- Settings-only exercises. Formation places the test field through the
-- normal garage start. No in-race resets or moves to manufacture a pass.
local M={}
local sites={
  a3_straight={s=22750,role='attack'},a3_entry={s=10100,role='attack'},
  a3_overlap={s=5860,role='overlap'},a4_defence={s=22650,role='defend'},
  a5_slow={s=2844,side=-1},a5_fast={s=6348,side=1},a5_crest={s=22389,side=1},
  a5_kerb={s=6388,side=-1},a5_wet={s=10547,side=-1}}
function M.valid(name) return sites[name]~=nil end
function M.update(s,r,rows,notify)
  local site=sites[s.testMode]
  if not site or not rows[1] then return end
  local trial=r.report.trial
  if not trial then
    trial={name=s.testMode,station=site.s,subject=s.script.playerVehicleId,state='waiting'}
    r.report.trial=trial
  end
  if trial.state=='ended' then return end
  local subject,other
  for _,v in ipairs(rows) do
    if v.id==trial.subject then subject=v
    elseif not other and not v.dnf and not v.finished then other=v end
  end
  if not subject then return end
  local c=r.cars[subject.id]
  local station=subject.progress%s.routeLengthM
  local function event(state,reason)
    trial.state=state;trial.reason=reason
    notify(s,'Test',reason,station,trial.subject)
  end
  if trial.state=='waiting' then
    if subject.dnf or subject.finished then event('ended','no_attempt');return end
    if station<site.s-60 or station>site.s+40 then return end
    if site.side then
      for _,v in ipairs(rows) do
        if v.id~=subject.id and not v.dnf and math.abs(v.progress-subject.progress)<80 then return end
      end
    else
      if not other or math.abs(other.progress-subject.progress)>150 then return end
      local defending=site.role=='defend'
      if (subject.progress>other.progress)~=defending then return end
      trial.lead=defending and subject.id or other.id
      trial.chaser=defending and other.id or subject.id
      trial.other=other.id
    end
    trial.start=r.time;trial.place=subject.position
    trial.touches=s.script.contactCount or 0
    event('active','scenario_start')
  end
  local elapsed=r.time-trial.start
  trial.elapsed=elapsed
  trial.positionChange=trial.place-subject.position
  trial.contacts=(s.script.contactCount or 0)-trial.touches
  trial.dnf=subject.dnf
  if subject.dnf or subject.finished or elapsed>30 then
    c.exercise=nil
    if trial.lead then r.cars[trial.lead].exercise=nil end
    event('ended',subject.dnf and 'retired' or 'window_ended')
    return
  end
  if site.side then
    -- A single input pulse. Release to the ordinary recovery controller.
    if elapsed==0 then c.exercise={steer=site.side*.46} else c.exercise=nil end
    if c.off and not trial.offAt then trial.offAt=r.time end
    if trial.offAt and not c.off and subject.speed>25 then
      trial.rejoinSec=r.time-trial.offAt
      event('ended','back_on_surface')
    end
  elseif other and other.id==trial.other then
    local gap=(trial.lead==subject.id and 1 or -1)*(subject.progress-other.progress)
    local lead=r.cars[trial.lead]
    if elapsed<14 and gap>4 then
      lead.exercise={pace=site.role=='overlap' and .83 or .88}
    else lead.exercise=nil end
    if math.abs(gap)<5 then trial.overlap=true end
    if gap< -12 then trial.passed=true;lead.exercise=nil;event('ended','pass_complete') end
  elseif trial.lead then
    r.cars[trial.lead].exercise=nil;event('ended','rival_missing')
  end
end
return M
