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
provider=lua.execute((root/'lua/common/gt3/nativeSurface650.lua').read_text())
fixture.update(chassisOrientation='rear_axle_kinematic',lineLengthM=200)
fixture['validation'].update(denseStepM=.5,footprintSamples=400)
assert provider.configure(lua.table_from(fixture,recursive=True),'scintilla','sro_gt3_sequential',context)
anchor=provider.sampleAtStation(50)
no_heading_error=lua.table_from([0,0])
settled_offset=lua.table_from([0,1.1])
ordinary=provider.selectConnection(anchor,settled_offset,no_heading_error,20,20)
smoothed=provider.selectConnection(anchor,settled_offset,no_heading_error,20,ordinary['length'],None,None,True)
assert smoothed['length']>ordinary['length'] and smoothed['minimumStrictClearance']>=.35
assert smoothed['peakAddedCurvature']<.01
near_edge=lua.table_from([0,1.8])
ordinary=provider.selectConnection(anchor,near_edge,no_heading_error,20)
smoothed=provider.selectConnection(anchor,near_edge,no_heading_error,20,None,None,None,True)
assert smoothed['length']==ordinary['length'] and smoothed['minimumStrictClearance']<.35
current=lua.table_from(dict(tangent=[1,0,0],lateral=[0,1,0]),recursive=True)
turn=lua.table_from(dict(tangent=[0,1,0],lateral=[-1,0,0]),recursive=True)
direction=lua.table_from([.98,.20,0])
rotated=provider.transportDirection(direction,current,turn,1)
assert rotated[1]<0 and rotated[2]>.97 and abs(rotated[1]/rotated[2]+.20/.98)<1e-8
original=provider.transportDirection(direction,current,turn,0)
assert original[1]>.97 and original[2]>.19
assert provider.transportDirection(lua.table_from([0,1,0]),current,turn,1) is None
print('PASS actual Lua selector: corridor feasibility, finite footprint, stable length under changing preferences, infeasible rejection')
