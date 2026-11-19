"""Synchronize route node commands with the production Lua governor (or --check)."""
import argparse
import json
from pathlib import Path
from lupa.luajit21 import LuaRuntime

ROOT=Path(__file__).resolve().parents[1]
MISSION=ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla'

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check',action='store_true')
    args=parser.parse_args()
    lua=LuaRuntime(unpack_returned_tuples=True)
    lua.execute("package.path=.....'/lua/common/?.lua;'..package.path",ROOT.as_posix())
    lua.execute('function log() end; function jsonReadFile() return {} end')
    lua.globals().governor=lua.execute((MISSION/'script.lua').read_text())()
    tune=lua.execute("for i=1,40 do local n,v=debug.getupvalue(governor.launchRaceChecked,i); if n=='getSectorTuning' then return v end end")
    assert tune is not None, 'Production sector function unavailable'
    path=MISSION/'race.race.json';race=json.loads(path.read_text());changes=0
    for index,node in enumerate(race['pathnodes']):
        tuning=tune(index);values=node['customFields']['values']
        for key,source in [('aiAggression','agg'),('aggression','agg'),('turnForceCoef','tf')]:
            target=round(tuning[source],4)
            if abs(values[key]-target)>1e-9:
                changes+=1;values[key]=target
    if args.check:
        assert changes==0, f'{changes} node fields disagree with governor'
    elif changes:
        path.write_text(json.dumps(race,indent=1)+'\n')
    print(f'{len(race["pathnodes"])} nodes checked; {changes} differing fields')

if __name__=='__main__': main()
