"""Force evaluator math and restored validated backward-pass reserve."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
source=(root/'lua/vehicle/gt3/nativeAi.lua').read_text()
assert 'longitudinalMax' in source, 'braking reserve must not reduce the lateral grip budget'
start=source.index('local function acc_eval_1(')
end=source.index('local acc_eval = acc_eval_2',start)
lua=LuaRuntime(unpack_returned_tuples=True)
linear,ellipse=lua.execute('local max,sqrt=math.max,math.sqrt;local function square(x) return x*x end\n'+source[start:end]+'return acc_eval_1,acc_eval_2')
for fn in (linear,ellipse):
    assert fn(900,7.5,.01)==0  # old reserve incorrectly exhausted lateral budget
    assert fn(900,10,.01,7.5)>0
    assert fn(1000,10,.01,7.5)==0  # actual cornering limit remains enforced
    assert fn(100,10,0,7.5)==7.5  # braking reserve remains in straight line
    for speed in (0,100,600,900):
        assert fn(speed,10,.01)==fn(speed,10,.01,10)
# The live backward pass consults the surface model first and falls back to
# the local force evaluator, passing the planned braking reserve as the
# optional fourth argument (instead of the old `or` selection on acc_max).
assert 'acc_eval(n1.speed, n1.acc_max, abs(n1.curvature))' in source
assert 'or acc_eval(n2SpeedSq, n2.acc_max, abs(n2.curvature), n2.gt3BrakeAccel)' in source
assert 'or acc_eval(vx_possible_next, n1.acc_max, abs(n1.curvature), n1.gt3BrakeAccel)' in source
assert 'or acc_eval(vx_tmp, n1.acc_max, abs(n1.curvature), n1.gt3BrakeAccel)' in source
assert source.count('M._gt3Surface.acceleration(') == 5
assert 'M._gt3Surface.acceleration(ego.speedSq,n,true) or acc_eval' in source  # following-distance brake budget
# The optional separate-axis evaluator remains mathematically defined, but the
# live native backward pass restores the coupled reserve from the 8:04 source.
assert ellipse(900,7.5,.01)==0
print('PASS force evaluator math and validated-source backward-pass reserve')
