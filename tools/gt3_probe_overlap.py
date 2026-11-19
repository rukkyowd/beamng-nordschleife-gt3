"""Retain speed intervals supported by at least two independent probe runs."""
from itertools import combinations
import numpy as np

def repeated_ranges(runs,coasting,minimum_samples=5):
    pairs=[]
    for a,b in combinations(sorted(runs),2):
        low=max(min(s for _,s in runs[a]),min(s for _,s in runs[b]))
        high=min(max(s for _,s in runs[a]),max(s for _,s in runs[b]))
        if low>=high:continue
        values={key:[(x,s)for x,s in runs[key]if low<=s<=high]for key in [a,b]}
        if min(map(len,values.values()))<minimum_samples:continue
        flat=[x for v in values.values()for x,_ in v]
        score=min(float(np.quantile([x for x,_ in v],.1))for v in values.values())if coasting else float(np.quantile(flat,.1))
        pairs.append(dict(low=low,high=high,values=values,score=score))
    breaks=sorted(set(x for r in pairs for x in [r['low'],r['high']]))
    sections=[]
    for low,high in zip(breaks,breaks[1:]):
        midpoint=(low+high)*.5
        active=[r for r in pairs if r['low']<=midpoint<=r['high']]
        if not active:continue
        chosen=min(active,key=lambda r:(r['score'],tuple(r['values'])))
        if sections and sections[-1]['cohort']is chosen and abs(sections[-1]['high']-low)<1e-9:sections[-1]['high']=high
        else:sections.append(dict(low=low,high=high,cohort=chosen))
    return sections
