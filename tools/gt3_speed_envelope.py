"""Bank/load-aware tire-force budgets; speed m/s, acceleration m/s²."""
import math
import numpy as np

G=9.80665

def tire_budget(speed,station,mu,downforce_coefficient):
    normal=speed*speed*(station['normalCurvature']+downforce_coefficient)+G*station['normalXYZ'][2]
    lateral=speed*speed*station['lateralCurvature']+G*station['leftXYZ'][2]
    capacity=mu*max(0,normal)
    longitudinal=math.sqrt(max(0,capacity*capacity-lateral*lateral))
    return normal,lateral,longitudinal

def corner_ceiling(station,mu_at,coefficient,max_speed):
    def feasible(speed):
        normal,lateral,_=tire_budget(speed,station,mu_at(speed),coefficient)
        return normal>0 and abs(lateral)<=mu_at(speed)*normal
    # Find the first infeasible interval; avoid jumping over a low-load gap.
    previous=0.
    for speed in np.linspace(0,max_speed,161)[1:]:
        if not feasible(float(speed)):
            lo,hi=previous,float(speed)
            for _ in range(30):
                mid=(lo+hi)*.5
                if feasible(mid):lo=mid
                else:hi=mid
            return lo,'tire_force_or_contact'
        previous=float(speed)
    return max_speed,'no_limit_in_calibrated_speed_domain'
