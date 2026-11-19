"""Stream an achieved telemetry capture into pace/pedal evidence, without replaying it."""
import argparse,json
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('capture',type=Path);p.add_argument('--output',type=Path);a=p.parse_args()
result={'capture':str(a.capture),'sampleCount':0,'firstTimeSim':None,'lastTimeSim':None,'maximumAbsSlipDeg':0,'peakSpeedKph':0,'pedalSeconds':{'power':0,'coast':0,'brake':0},'firstNodeTimesSim':{}}
previous=None
for line in a.capture.open(encoding='utf-8'):
 try:r=json.loads(line)
 except json.JSONDecodeError:continue
 if 'speedKph' not in r:continue
 t=r.get('simTime');
 if not isinstance(t,(int,float)):continue
 dt=max(0,min(.1,t-previous)) if previous is not None else 0;previous=t
 result['sampleCount']+=1
 if result['firstTimeSim'] is None:result['firstTimeSim']=t
 result['lastTimeSim']=t
 result['maximumAbsSlipDeg']=max(result['maximumAbsSlipDeg'],abs(r.get('bodySlipAngleDeg') or 0))
 result['peakSpeedKph']=max(result['peakSpeedKph'],r['speedKph'])
 pedal='brake' if (r.get('brake') or 0)>.01 else ('power' if (r.get('throttle') or 0)>.01 else 'coast')
 result['pedalSeconds'][pedal]+=dt
 n=r.get('nearestNodeId')
 if n is not None:result['firstNodeTimesSim'].setdefault(str(n),t)
text=json.dumps(result,indent=2)
if a.output:a.output.write_text(text,encoding='utf-8')
else:print(text)
