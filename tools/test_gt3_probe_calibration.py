from fit_gt3_probe_calibration import coast_energy_resistance,fit_direct_aero_model
# Constant speed uphill would require propulsion; passive resistance is negative.
a={'speedMps':20,'cgPosXYZ':[0,0,0]};b={'speedMps':20,'cgPosXYZ':[10,0,1]}
assert abs(coast_energy_resistance(a,b,10)+.980665)<1e-9
sources=[{'requestedKph':v,'run':str(i)} for i,v in enumerate([120,120,180,180,250,250])]
bins=[dict(minSpeedMps=25,maxSpeedMps=30,coefficientMedian=.00146,coefficientP10=.00145,runs=['a','b']),dict(minSpeedMps=60,maxSpeedMps=69,coefficientMedian=.00144,coefficientP10=.00143,runs=['c','d'])]
m=fit_direct_aero_model(bins,sources)
assert m and m['coefficient']==.00143 and m['calibratedMaxSpeedMps']==69
assert fit_direct_aero_model(bins,sources[:4]) is None
bins[1]['coefficientMedian']=.002
assert fit_direct_aero_model(bins,sources) is None
print('PASS: gravity correction, repeated speed coverage, continuous aero fit gate, inconsistent coefficient rejection')
