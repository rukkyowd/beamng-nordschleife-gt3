from pathlib import Path
from lupa.luajit21 import LuaRuntime
from build_gt3_capability_report import coast_resistance
assert abs(coast_resistance({'simTime':0,'posXYZ':[0,0,0],'speedMps':20},
                            {'simTime':2,'posXYZ':[0,0,0],'speedMps':18},38)-1)<1e-9
root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
model=lua.execute((root/'lua/common/gt3/nativeCoastPlanner.lua').read_text())
profile=lua.table_from({'schemaVersion':1,'vehicleModel':'scintilla','vehicleConfig':'sro_gt3_sequential',
                       'entries':[{'gear':3,'minSpeedMps':40,'maxSpeedMps':45,'resistanceMps2':.78}]},recursive=True)
assert model.configure(profile,'scintilla','vehicles/scintilla/sro_gt3_sequential.pc')
assert model.calibratedResistance(3,42)==.78
assert model.calibratedResistance(4,42)==0
assert model.calibratedResistance(3,60)==0
assert not model.configure(profile,'vivace','sro_gt3_sequential.pc')
assert model.calibratedResistance(3,42)==0
print('PASS grade-corrected coast measurement and configuration/gear/speed-scoped calibration without extrapolation')
