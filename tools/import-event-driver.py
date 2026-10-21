"""Audited, bounded OMNI mirror input -> offline native MHD driver and MMS orbit.

No filling missing plasma. Native BATS-R-US handles propagation from one explicitly
approximated fixed reference plane; source UTC order is never sorted or relabeled.
"""
from pathlib import Path
import argparse, datetime as dt, hashlib, json, os, sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'.runtime/python-libs'))
os.environ['SPACEPY']=str(ROOT/'.runtime/spacepy')
import numpy as np
import cdflib
import spacepy
from spacepy.coordinates import Coords
from spacepy.time import Ticktock

RE=6378000.0
MMS_NAME='mms1_fgm_srvy_l2_20230424_v5.399.0.cdf'
MMS_SHA='5df63869ee056b69aa1c94e837b4859ddf0e5c852cf4bd5f2441944552ef84e3'
PARAMS=['Time','omni1_imf_mag','omni1_imf','omni1_sw_n','omni1_sw_t','omni1_sw_v','omni1_sw_vgse','omni1_sw_pdyn','omni1_bsn']

def sha(path):
    with Path(path).open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def epoch(text):return dt.datetime.fromisoformat(text.replace('Z','+00:00')).timestamp()
def save(path,data):
    path.parent.mkdir(parents=True,exist_ok=True)
    path.write_text(json.dumps(data,ensure_ascii=False,separators=(',',':'),allow_nan=False),encoding='utf-8')
def local(v):return (np.asarray(v)[...,[0,2,1]]*[-1,1,1]).tolist()

def usable(row, fills):
    """Reject declared HAPI fills and documented original OMNI 9-series fills."""
    try:
        if len(row)!=9 or any(not isinstance(row[k],list) or len(row[k])!=3 for k in [2,6,8]):return False
        for index, native_fill in [(2,9999.99),(3,999.99),(4,9999999.),(6,99999.9),(8,9999.99)]:
            values=np.atleast_1d(np.asarray(row[index],dtype=float))
            if not np.isfinite(values).all() or np.any(values<=-1e30):return False
            for fill in [fills[index],native_fill]:
                if np.isclose(values,fill,rtol=0,atol=1e-3).any():return False
        return bool(row[3]>0 and row[4]>0 and row[6][0]<-1)
    except (ValueError,TypeError,IndexError):return False

def convert(raw_path,info_path,source_url,output_dir):
    raw=json.loads(raw_path.read_text(encoding='utf-8'))
    info=json.loads(info_path.read_text(encoding='utf-8'))
    if not isinstance(raw,list) or [p['name'] for p in info['parameters']]!=PARAMS:raise ValueError('Unexpected official mirror parameter order')
    expected={'omni1_imf':'nT','omni1_sw_n':'cm-3','omni1_sw_t':'K','omni1_sw_vgse':'km/s','omni1_bsn':'Re'}
    if any(p['name'] in expected and p['units']!=expected[p['name']] for p in info['parameters']):raise ValueError('Unexpected physical units')
    fills={i:float(p['fill']) for i,p in enumerate(info['parameters']) if i in [2,3,4,6,8]}
    start=epoch('2023-04-24T09:27:00Z');evaluate=epoch('2023-04-24T09:40:00Z');end=epoch('2023-04-24T09:48:00Z')
    selected=[r for r in raw if start<=epoch(r[0])<=epoch('2023-04-24T09:52:00Z')]
    if len(selected)!=26 or not all(usable(r,fills) for r in selected):raise ValueError('Selected first complete driver interval is no longer complete; do not fill')
    if any(epoch(b[0])-epoch(a[0])!=60 for a,b in zip(selected,selected[1:])):raise ValueError('Original input order/cadence changed')
    rows=[]
    for r in selected:
        instant=dt.datetime.fromtimestamp(epoch(r[0]),dt.timezone.utc).replace(tzinfo=None)
        # Source metadata says both vectors are GSE, so transform BOTH per epoch.
        c=Coords(np.array([r[2],r[6]],dtype=float),'GSE','car',use_irbem=False,
                 ticks=Ticktock([instant,instant],'UTC')).convert('GSM','car').data
        matrix=Coords(np.eye(3),'GSE','car',use_irbem=False,ticks=Ticktock([instant]*3,'UTC')).convert('GSM','car').data
        rows.append({'utc_s':epoch(r[0]),'source_utc':r[0],'valid':True,'b_gsm_t':(c[0]*1e-9).tolist(),'u_gsm_m_s':(c[1]*1e3).tolist(),
                     'n_m3':r[3]*1e6,'temperature_k':r[4],'reference_position_gse_rp':r[8],
                     'source_b_gse_nt':r[2],'source_u_gse_km_s':r[6],'gse_to_gsm_row_matrix':matrix.tolist(),
                     'source_quality':'finite/non-fill provider values; original CDF quality counters unavailable'})
    reference_x=float(np.median([r[8][0] for r in selected]))
    min_ux=min(abs(r['u_gsm_m_s'][0]) for r in rows)
    delay=(32-reference_x)*RE/min_ux
    uncertainty=max(abs(r[8][0]-reference_x) for r in selected)*RE/min_ux
    if rows[-1]['utc_s']<end+delay+60:raise ValueError('Insufficient future BSN samples for native upstream propagation')
    all_eight=[r for r in raw if epoch('2023-04-24T08:00:00Z')<=epoch(r[0])<=epoch('2023-04-24T10:20:00Z')]
    missing=[r[0] for r in all_eight if not usable(r,fills)]
    metadata={'title':'2023-04-24 실측 OMNI · 연속 제공 구간 09:27–09:52 UTC','event_id':'2023-04-24',
      'source_url':source_url,'source_sha256':sha(raw_path),'source_revision':'CDAWeb OMNI_HRO_1MIN via CNES/CDPP-AMDA HAPI; retrieval 2026-10-19',
      'coordinate':'GSM','source_coordinate':'GSE','units':'SI','time_basis':'bow_shock_nose_UTC','reference_time_basis':'bow_shock_nose_UTC',
      'start_utc_s':start,'evaluation_start_utc_s':evaluate,'end_utc_s':end,'boundary_x_rp':32.0,'reference_x_rp':reference_x,'radius_m':RE,'max_gap_s':90,
      'electron_ion_temperature_ratio':0.0,
      'quality_policy':'Require every selected 60-second provider record to be finite, not declared HAPI fill or documented original OMNI 9-series fills, and physically positive n/T; no deleted or reconstructed samples. Original CDF spacecraft/interpolation/uncertainty flags are not available in this mirror: no flag-zero claim.',
      'coordinate_conversion':{'library':'SpacePy','version':spacepy.__version__,'numpy_version':np.__version__,'cdflib_version':cdflib.__version__,'method':'GSE to GSM at original BSN UTC for both B and U; use_irbem=False. Per-row source vectors and row-vector rotation matrix retained. Converted GSM components then advect unchanged: frozen-frame approximation.'},
      'source_re_m_assumption':RE,'source_re_definition_independently_verified':False,
      'source_re_6371200_alternative_timing_difference_bound_s':reference_x*abs(RE-6371200.0)/min_ux,
      'propagation_method':'Preserve original BSN UTC. IMF.dat #SATELLITEXYZ uses the median source BSN X as one fixed +X-normal plane. Official get_solar_wind_point propagates to +32 RE with local U. #TIMEDELAY=0: no second L1 delay. Variable reference position, tilted fronts and transverse structure are unresolved assumptions.',
      'reference_x_range_rp':[min(r[8][0] for r in selected),max(r[8][0] for r in selected)],
      'max_native_boundary_advance_s':delay,'reference_position_timing_uncertainty_bound_s':uncertainty,
      'blocked_original_interval':{'start':'2023-04-24T08:00:00Z','stop':'2023-04-24T10:20:00Z','provided_records':len(all_eight),'missing_plasma_records':len(missing),'missing_utc':missing,'executable':False},
      'limitations':'AMDA authoritative archive copy, not a byte-identical original NASA CDF hash. Source interpolation/spacecraft flags are unavailable. Complete means non-fill in this provider only. Selected shorter interval differs from original 10:01–10:20 GAMERA comparison. Fixed median BSN plane and planar advection approximate timing; source BSN position varies and frequently repeats 30 RE; the cause is not verified. Source RE is interpreted as model RE=6378000 m; exact source RE definition was not independently verified. GSM components are rotated at original BSN epoch then advected unchanged. Native interpolation treats one-minute average timestamps as knots; subminute timing is unresolved. Only 13 minutes dynamic conditioning, no full-storm convergence claim. Proton temperature is used with Te/Ti=0, preserving prior single-fluid pressure assumption; electron pressure is not measured.'}
    data={'schema':'solar-wind-driver/1','metadata':metadata,'rows':rows}
    mms=ROOT/'.runtime/matched-event-raw'/MMS_NAME
    if sha(mms)!=MMS_SHA:raise ValueError('Original MMS CDF hash changed')
    cdf=cdflib.CDF(mms)
    if cdf.varattsget('mms1_fgm_r_gsm_srvy_l2')['COORDINATE_SYSTEM']!='GSM':raise ValueError('MMS orbit coordinate changed')
    times=cdflib.cdfepoch.to_datetime(cdf.varget('Epoch_state')).astype('datetime64[ms]').astype(np.int64)/1000
    positions=np.asarray(cdf.varget('mms1_fgm_r_gsm_srvy_l2'),dtype=float)*1000
    mask=(times>=start-30)&(times<=end+30)
    pt=times[mask];pp=positions[mask]
    if len(pt)<2 or pt[0]>start or pt[-1]<end or np.max(np.diff(pt))>31 or not np.isfinite(pp).all():raise ValueError('Missing definitive ephemeris coverage')
    trajectory={'coordinate':'LOCAL_SUN_MINUS_X_NORTH_PLUS_Y','units':'SI','time_basis':'UTC','title':'MMS1 definitive 30 s actual orbit · 2023-04-24 observed-driver case',
      'source_url':'https://lasp.colorado.edu/mms/sdc/public/files/api/v1/download/science?file='+MMS_NAME,'source_sha256':MMS_SHA,
      'rows':[{'time_s':float(t),'position_m':p} for t,p in zip(pt,local(pp))]}
    driver_path=output_dir/'event-driver-20230424.json';track_path=output_dir/'event-mms1-trajectory.json'
    save(driver_path,data);save(track_path,trajectory)
    save(output_dir/'event-driver-20230424.manifest.json',{'schema':'solar-wind-driver-manifest/1','processed_sha256':sha(driver_path),'trajectory_sha256':sha(track_path),'raw_sha256':sha(raw_path),'raw_info_sha256':sha(info_path),'source_url':source_url,'event_id':'2023-04-24'})
    print(json.dumps({'driver_rows':len(rows),'reference_x_rp':reference_x,'max_boundary_advance_s':delay,'timing_uncertainty_bound_s':uncertainty,'blocked_full_interval_missing':len(missing),'trajectory_rows':len(pt)},ensure_ascii=False))

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--raw',type=Path,required=True);p.add_argument('--info',type=Path,required=True);p.add_argument('--source-url',required=True)
    p.add_argument('--output',type=Path,default=ROOT/'assets/research');a=p.parse_args()
    convert(a.raw,a.info,a.source_url,a.output)
