"""Report divergence on the display grid; never call it solver face-divB.
Restrict to 4-20 RE and exclude missing neighbors and outer stencil edges.
"""
from pathlib import Path
import json
import sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'.runtime/python-libs'))
import numpy as np

path=ROOT/'assets/research/earth-pressure-pulse.json'
data=json.loads(path.read_text(encoding='utf-8'))
axes=[np.asarray(a) for a in data['axes_m']]
shape=tuple(len(a) for a in axes[::-1])
spacing=[float(a[1]-a[0]) for a in axes]
z,y,x=np.meshgrid(axes[2],axes[1],axes[0],indexing='ij')
radius=np.sqrt(x*x+y*y+z*z)/data['metadata']['radius_m']
rows=[];all_values=[]
for frame in data['frames']:
    fields=frame['fields'];b=[np.asarray(fields[k]).reshape(shape) for k in ['bx','by','bz']]
    valid=np.asarray(frame['valid'],dtype=bool).reshape(shape)
    mask=valid.copy()
    for axis in range(3):
        mask &= np.roll(valid,1,axis=axis)&np.roll(valid,-1,axis=axis)
        first=[slice(None)]*3;last=first.copy();first[axis]=0;last[axis]=-1
        mask[tuple(first)]=False;mask[tuple(last)]=False
    norm=np.sqrt(sum(v*v for v in b))
    divergence=sum(np.gradient(b[component],spacing[component],axis=2-component,edge_order=2) for component in range(3))
    mask &= (radius>=4)&(radius<=20)&(norm>1e-10)
    values=np.abs(divergence[mask])*max(spacing)/norm[mask]
    all_values.append(values)
    rows.append({'time_s':frame['time_s'],'n':int(values.size),'median_abs_divB_dx_over_B':float(np.median(values)),
                 'p95_abs_divB_dx_over_B':float(np.quantile(values,.95)),'max_abs_divB_dx_over_B':float(values.max())})
values=np.concatenate(all_values)
result={'scope':'Display-grid central-difference diagnostic only, 4-20 RE, |B|>0.1 nT, valid six-neighbor stencil. Not original AMR face divergence, a Faraday residual, conservation certification or grid convergence.',
        'source_sha256':data['metadata']['source_sha256'],'n':int(values.size),'median':float(np.median(values)),
        'p95':float(np.quantile(values,.95)),'frames':rows}
(ROOT/'docs/validation/mhd-display-divb.json').write_text(json.dumps(result,indent=2))
data['metadata']['display_grid_median_abs_divB_dx_over_B']=result['median']
data['metadata']['display_grid_divB_scope']=result['scope']
temporary=path.with_suffix('.json.part')
temporary.write_text(json.dumps(data,ensure_ascii=False,separators=(',',':'),allow_nan=False),encoding='utf-8');temporary.replace(path)
print(json.dumps({'n':result['n'],'median':result['median'],'p95':result['p95'],'scope':result['scope']}))
