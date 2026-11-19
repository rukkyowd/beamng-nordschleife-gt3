"""Apply the two symmetric native planner integration hooks, with exact counts."""
from pathlib import Path
path=Path(__file__).resolve().parents[1]/'lua/vehicle/gt3/nativeAi.lua'
source=path.read_text()
changes=[
('  densifyPlan(plan, route.path)',
 '  for _=1,(M._gt3Surface.activeLine(parameters) and 12 or 1) do densifyPlan(plan, route.path) end'),
('  if M._gt3RoadGuard.enforcePlan(plan,ego,parameters)>0 then updatePlanLen(plan,1,plan.planCount) end',
 '  if M._gt3RoadGuard.enforcePlan(plan,ego,parameters)>0 then updatePlanLen(plan,1,plan.planCount) end\n'
 '  if M._gt3Surface.applyLine(plan,ego,parameters)>0 then updatePlanLen(plan,1,plan.planCount) end'),
("  lastNode.gt3ConstraintReason='horizon_endpoint'",
 "  M._gt3Surface.annotatePlan(plan,ego,parameters)\n  lastNode.gt3ConstraintReason='horizon_endpoint'"),
('n1.speed = min(n1.acc_max / max(abs(n1.curvature), 1e-30), gN * g / max(n1.curvatureZ, 1e-30)) -- available centripetal acceleration * radius',
 'n1.speed = min(n1.acc_max / max(abs(n1.curvature), 1e-30), gN * g / max(n1.curvatureZ, 1e-30)) -- available centripetal acceleration * radius\n'
 '    M._gt3Surface.applyCeiling(n1)')]
for old,new in changes:
    if source.count(new)==2:continue
    assert source.count(old)==2,(old,source.count(old))
    source=source.replace(old,new)
path.write_text(source)
print('Wired both native planners: densification, measured line/corridor, force annotation and physical ceiling')
