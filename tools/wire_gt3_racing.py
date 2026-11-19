"""Validate the explicit GT3 lifecycle wiring. Does not restore legacy profiles."""
from pathlib import Path
import json
root=Path(__file__).resolve().parents[1]
flow=json.loads((root/'flowEditor/RaceScenario/race.flow.json').read_text())
g=flow['graphs']['11']
assert sum(n['type']=='aggressionModifierNode' for n in g['nodes'].values())==5
assert all(n['type'] in ('aggressionModifierNode','macro/io') for n in g['nodes'].values())
for graph in flow['graphs'].values():
    nodes=graph.get('nodes',{})
    for link in graph.get('links',[]):
        assert str(link[0]) in nodes and str(link[2]) in nodes, ('dangling link',link)
countdown=flow['graphs']['46']
assert [29,'finished',160100,'flow',False] in countdown['links']
assert [29,'ongoing',160047,'flow',False] in countdown['links']
assert flow['graphs']['35']['nodes']['160036']['data']['phase']=='staged'
assert flow['graphs']['38']['nodes']['160039']['data']['phase']=='release'
assert flow['graphs']['49']['nodes']['160101']['data']['phase']=='monitor'
print('PASS five uniform pilots, explicit stage/GO/finish wiring, no dangling graph links')
