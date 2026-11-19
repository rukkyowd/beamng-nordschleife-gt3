from gt3_probe_overlap import repeated_ranges
runs={'a':[(2,30+i*.2)for i in range(11)],'b':[(2.1,30+i*.2)for i in range(11)],'c':[(2.4,33+i*.2)for i in range(11)],'d':[(2.5,33+i*.2)for i in range(11)]}
old=repeated_ranges({k:runs[k]for k in ['a','b']},True);new=repeated_ranges(runs,True)
assert len(old)==1 and len(new)==2
assert new[0]['low']==30 and new[0]['high']==32 and new[1]['low']==33 and new[1]['high']==35
assert not any(r['low']<=32.5<=r['high']for r in new),'Never bridge an unsupported gap'
assert repeated_ranges({'a':runs['a']},True)==[],'One file is not repeated evidence'
runs['e']=[(1.8,31+i*.2)for i in range(11)]
sections=repeated_ranges(runs,True)
assert any(r['low']<=31.5<=r['high']and r['cohort']['score']==1.8 for r in sections)
assert all(len(v)>=5 for r in sections for v in r['cohort']['values'].values())
assert all(a['high']<=b['low'] for a,b in zip(sections,sections[1:]))
print('PASS independent repeated intervals, adding disjoint data preserves coverage, conservative overlap and unsupported-gap exclusion')
