"""Regression for the actual aiRace mission entry, not only the legacy scenario."""
from pathlib import Path
import json
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
mission=root/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-scintilla-gt3-nordschleife'
flow=json.loads((mission/'gt3Race.flow.json').read_text())
for graph in flow['graphs'].values():
    nodes=graph['nodes']
    for link in graph.get('links',[]):
        assert str(link[0]) in nodes and str(link[2]) in nodes, link
    for n in nodes.values():
        if '/' not in n['type']:
            assert n['type'].endswith('Node'), ('BeamNG custom-node discovery requires *Node.lua', n['type'])
            assert (mission/'customNodes'/f"{n['type']}.lua").exists(), n['type']
assert [182,'aiVehIds',8100001,'vehicleIds',False] in flow['graphs']['35']['links']
assert [206,'aiVehIds',8100004,'vehicleIds',False] in flow['graphs']['49']['links']
assert [237,'active',8100004,'flow',False] in flow['graphs']['49']['links']
assert '78' not in flow['graphs']['49']['nodes']
for gid,nid in [('38','8100005'),('211','8100006'),('69','8100007')]:
    assert flow['graphs'][gid]['nodes'][nid]['data']['phase']=='release'
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().missionFolder='/'+mission.relative_to(root).as_posix()
ctor=lua.execute((mission/'constructor.lua').read_text())()
assert ctor.getFgPath(lua.table_from({'missionFolder':lua.globals().missionFolder})).endswith('/gt3Race.flow.json')
lua.execute('''
ui_imgui={ImVec4=function() return {} end}
_flowgraph_createNode=function(c) return c end
local registered={}
extensions={gt3RaceControl={
 setPhase=function(id,phase) if id~=7 then registered[id]=phase end end,
 unregister=function(id) registered[id]=nil end,
 onClientEndMission=function() for id in pairs(registered) do registered[id]=nil end end}}
_testRegistered=registered
''')
lua.globals().Node=lua.execute((mission/'customNodes/gt3MissionPilotNode.lua').read_text())
lua.execute('''
local n=setmetatable({data={phase='staged'},pinIn={flow={value=true},vehicleIds={value={7,101,202}},raceData={}},pinOut={flow={}}},{__index=Node})
n:work();assert(_testRegistered[101]=='staged' and not _testRegistered[7])
n.data.phase='racing';n:work();assert(_testRegistered[202]=='racing')
n.pinIn.raceData.value={states={[101]={complete=true},[202]={complete=false}}};n:work()
assert(not _testRegistered[101] and _testRegistered[202]=='racing')
n.data.phase='release';n:work();assert(next(_testRegistered)==nil)
n.pinIn.vehicleIds.value=nil;n.data.phase='staged';n:work();assert(next(_testRegistered)==nil)
''')
for p in (mission/'customNodes').glob('*.lua'):
    lua.execute('assert(loadstring(...))',p.read_text())
print('PASS actual aiRace constructor override, graph endpoints, native-node dependencies, spawned-ID lifecycle and finish/reset cleanup')
