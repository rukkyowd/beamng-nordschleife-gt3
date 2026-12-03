"""Stream completed lap evidence and pedal attribution from native telemetry."""
import argparse,json,collections,gzip
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('capture',type=Path);p.add_argument('--output',type=Path,required=True);a=p.parse_args()
laps=[];previous=None;oldnode=None;start=0;state=None
capture=gzip.open(a.capture,'rt',encoding='utf-8') if a.capture.suffix=='.gz' else a.capture.open(encoding='utf-8')
for line in capture:
 try:r=json.loads(line)
 except json.JSONDecodeError:continue
 if 'speedKph' not in r:continue
 t=r['simTime'];n=r.get('nearestNodeId');dt=max(0,min(.1,t-previous)) if previous is not None else 0;previous=t
 if state is None:state={'startSim':start,'pedalSeconds':collections.Counter(),'brakeReasonSeconds':collections.Counter(),'underTargetNoPowerSeconds':0,'maximumSlipDeg':0,'peakSpeedKph':0,'firstNodeTimesSim':{}}
 if oldnode is not None and n is not None and oldnode>1000 and n<15 and t-start>200:
  state.update(endSim=t,elapsedSeconds=t-start,completed=True);laps.append(state);start=t
  state={'startSim':start,'pedalSeconds':collections.Counter(),'brakeReasonSeconds':collections.Counter(),'underTargetNoPowerSeconds':0,'maximumSlipDeg':0,'peakSpeedKph':0,'firstNodeTimesSim':{}}
 oldnode=n
 if n is not None and n%50==0:state['firstNodeTimesSim'].setdefault(str(n),t)
 throttle=r.get('throttle') or 0;brake=r.get('brake') or 0
 state['pedalSeconds']['brake' if brake>.01 else ('power' if throttle>.01 else 'coast')]+=dt
 if brake>.01:
  d=r.get('pedalDecision') or {};state['brakeReasonSeconds'][d.get('reason','unknown')+('/native' if d.get('nativeBrake',0)>.01 else '/added')]+=dt
 if throttle<=.01 and brake<=.01 and (r.get('targetSpeed') or 0)*3.6-r['speedKph']>10:state['underTargetNoPowerSeconds']+=dt
 state['maximumSlipDeg']=max(state['maximumSlipDeg'],abs(r.get('bodySlipAngleDeg') or 0));state['peakSpeedKph']=max(state['peakSpeedKph'],r['speedKph'])
capture.close()
if state:state.update(endSim=previous,elapsedSeconds=previous-start,completed=False);laps.append(state)
a.output.parent.mkdir(parents=True,exist_ok=True)
a.output.write_text(json.dumps({'capture':str(a.capture),'laps':laps},indent=2),encoding='utf-8')
print([(r['completed'],r['elapsedSeconds'],dict(r['pedalSeconds'])) for r in laps])
