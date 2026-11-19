from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
provider=lua.execute((root/'lua/common/gt3/nativeSurfaceModel.lua').read_text())
fixture=dict(schemaVersion=1,kind='gt3_physical_surface',lineReference='front',vehicleModel='scintilla',vehicleConfig='sro_gt3_sequential',level='fixture',vehicle=dict(widthM=2,lengthM=4.71),lengthM=200,downforceCoefficient=.0014,sourceHashes={'line_candidate.json':'fixture'},validation=dict(footprintViolations=0,wallFootprintViolations=0))
fixture['stations']=[dict(s=i*5,center=[i*5,0,0],preferred=[i*5,0,0],preferredDerivative=[1,0,0],up=[0,0,1],left=[0,1,0],low=-2,high=2,roadLow=-4.1,roadHigh=4.1,junction=False) for i in range(40)]
context=lua.table_from(dict(level='fixture',mapVerified=True,sourceHash='fixture',widthM=2,lengthM=4.71))
assert provider.configure(lua.table_from(fixture,recursive=True),'scintilla','sro_gt3_sequential',context)
anchor=provider.sampleAtStation(50);delta=lua.table_from([0,1.5]);derivative=lua.table_from([0,.2])
first=provider.selectConnection(anchor,delta,derivative,20)
assert first['feasible'] and first['length']<20
for preferred in (8,40,12,30,18):
    next_choice=provider.selectConnection(anchor,delta,derivative,preferred,first['length'])
    assert next_choice['feasible'] and next_choice['length']==first['length']
bad=provider.selectConnection(anchor,lua.table_from([0,5]),lua.table_from([0,0]),20,first['length'])
assert not bad['feasible'] and bad['minimumClearance']<0
print('PASS actual Lua selector: corridor feasibility, finite footprint, stable length under changing preferences, infeasible rejection')
