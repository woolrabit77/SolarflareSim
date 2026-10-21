"""Inspect completed original BATS-R-US AMR cells, not a drawn deformation.
Diagnostics are coarse-grid physical checks, not observed-boundary accuracy.
"""
from pathlib import Path
import argparse
import hashlib
import json
import math
import re
import sys
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'.runtime/python-libs'))
import numpy as np


def header_value(text,key):
    return text.split(key+'\n',1)[1].splitlines()[0].split()[0]


def source_frame(path):
    raw=path.read_bytes()
    dtype=np.dtype([('length','<i4'),('values','<f8',(15,)),('end','<i4')])
    if len(raw)%dtype.itemsize:raise ValueError('Incomplete Fortran record')
    record=np.frombuffer(raw,dtype=dtype)
    if not np.all(record['length']==120) or not np.all(record['end']==120):raise ValueError('Unexpected source precision/record layout')
    cells=record['values'].copy()
    header=path.with_name(path.name.replace('_pe0000.idl','.h')).read_text()
    if not header.split('#PLOTVARIABLE\n',1)[1].splitlines()[1].startswith('Rho Ux Uy Uz Bx By Bz P jx jy jz'):
        raise ValueError('Unrecognized dimensional source variables')
    return {'time_s':float(header_value(header,'#TIMESIMULATION')),'cells':cells,'raw_file':path.name,'sha256':hashlib.sha256(raw).hexdigest()}


def sample(frame,point):
    cells=frame['cells'];p=np.array(point)
    inside=np.all(np.abs(cells[:,1:4]-p)<=cells[:,0,None]*0.5+1e-9,axis=1)
    selected=cells[inside]
    if len(selected)!=1:raise ValueError(f'Probe must be strictly inside exactly one original cell: {point}: {len(selected)}')
    c=selected[0]
    return {'position_gsm_re':point,'source_cell_center_re':c[1:4].tolist(),'source_cell_width_re':float(c[0]),
            'n_proton_equivalent_cm3':float(c[4]),'u_km_s':c[5:8].tolist(),'b_nt':c[8:11].tolist(),
            'b_magnitude_nt':float(np.linalg.norm(c[8:11])),'p_npa':float(c[11]),'j_uA_m2':c[12:15].tolist()}


def reversal(frame):
    cells=frame['cells'];yz=np.array([0.13,0.17])
    line=cells[np.all(np.abs(cells[:,2:4]-yz)<=cells[:,0,None]*0.5+1e-9,axis=1)]
    line=line[(line[:,1]>3.5)&(line[:,1]<22)]
    line=line[np.argsort(line[:,1])]
    crossings=[]
    for left,right in zip(line[:-1],line[1:]):
        if left[10]>0 and right[10]<=0:
            fraction=left[10]/(left[10]-right[10])
            crossings.append(float(left[1]+fraction*(right[1]-left[1])))
    return max(crossings) if crossings else None


def analyze(folder):
    if not (folder/'BATSRUS.DONE').exists():raise ValueError('Only normally completed runs can be evaluated')
    frames=sorted((source_frame(p) for p in (folder/'GM/IO2').glob('*_t*_pe0000.idl')),key=lambda f:f['time_s'])
    if len(frames)<2:raise ValueError('Need actual physical evolution')
    rows=[]
    for frame in frames:
        cells=frame['cells'];outside=np.linalg.norm(cells[:,1:4],axis=1)>2.5
        row={'time_s':frame['time_s'],'raw_file':frame['raw_file'],'sha256':frame['sha256'],
             'finite':bool(np.isfinite(cells).all()),'nonnegative_density_pressure_outside_body':bool(np.all(cells[outside,4]>=0) and np.all(cells[outside,11]>=0)),
             'dayside_bz_reversal_proxy_re':reversal(frame),'upstream':sample(frame,[22.3,0.13,0.17]),
             'dayside_inside':sample(frame,[6.1,0.13,0.17]),
             'tail_north':sample(frame,[-20.3,0.13,5.1]),'tail_south':sample(frame,[-20.3,0.13,-5.1])}
        rows.append(row)
    first,last=rows[0],rows[-1]
    checks={'finite_completed_cells':all(r['finite'] for r in rows),
            'nonnegative_density_pressure':all(r['nonnegative_density_pressure_outside_body'] for r in rows),
            'actual_time_increases':all(a['time_s']<b['time_s'] for a,b in zip(rows[:-1],rows[1:])),
            'upstream_density_pulse_arrived':abs(first['upstream']['n_proton_equivalent_cm3']-5)<0.5 and abs(last['upstream']['n_proton_equivalent_cm3']-20)<1.0,
            'dayside_proxy_moves_earthward':first['dayside_bz_reversal_proxy_re'] is not None and last['dayside_bz_reversal_proxy_re'] is not None and last['dayside_bz_reversal_proxy_re']<first['dayside_bz_reversal_proxy_re'],
            'opposite_tail_lobes':last['tail_north']['b_nt'][0]*last['tail_south']['b_nt'][0]<0}
    return {'schema':'mhd-pulse-diagnostics/1','source_job':str(folder),'parameters_sha256':hashlib.sha256((folder/'PARAM.in').read_bytes()).hexdigest(),
            'checks':checks,'rows':rows,'scope':'Completed original Cartesian AMR cell fields. Cell-constant off-axis probes. Dayside proxy linearly locates the last +Bz to -Bz crossing along GSM (x,0.13,0.17) RE; it is not an observed or traced magnetopause and precision is limited by 0.8-3.2 RE cells. Tail sign and positivity checks do not establish resolution convergence, conservation accuracy or real-event fidelity.'}


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('job',type=Path);args=parser.parse_args()
    result=analyze(args.job)
    destination=ROOT/'docs/validation/mhd-pulse-diagnostics.json'
    destination.write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8')
    print(json.dumps({'checks':result['checks'],'first':result['rows'][0],'last':result['rows'][-1]},ensure_ascii=False,indent=2))
