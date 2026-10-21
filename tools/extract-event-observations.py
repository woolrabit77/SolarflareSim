"""Extract independent MMS1 FGM minute means for the new observed-driver run.

Uses the pinned original CDF offline. No model values, time fitting or amplitude
correction enter this extraction. Existing GAMERA comparison is untouched.
"""
from pathlib import Path
import datetime as dt
import hashlib
import json
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / '.runtime/python-libs'))
import cdflib
import numpy as np

NAME = 'mms1_fgm_srvy_l2_20230424_v5.399.0.cdf'
SHA = '5df63869ee056b69aa1c94e837b4859ddf0e5c852cf4bd5f2441944552ef84e3'


def extract():
    path = ROOT / '.runtime/matched-event-raw' / NAME
    with path.open('rb') as stream:
        if hashlib.file_digest(stream, 'sha256').hexdigest() != SHA:
            raise ValueError('Original definitive MMS CDF hash mismatch')
    cdf = cdflib.CDF(path)
    for variable, unit in [('mms1_fgm_b_gsm_srvy_l2', 'nT'),
                           ('mms1_fgm_r_gsm_srvy_l2', 'km')]:
        a = cdf.varattsget(variable)
        if a['UNITS'] != unit or a['COORDINATE_SYSTEM'] != 'GSM':
            raise ValueError('MMS coordinate or unit changed')
    times = cdflib.cdfepoch.to_datetime(cdf.varget('Epoch')).astype('datetime64[ns]').astype(np.int64) / 1e9
    b = np.asarray(cdf.varget('mms1_fgm_b_gsm_srvy_l2'), dtype=float)
    flags = cdf.varget('mms1_fgm_flag_srvy_l2')
    pt = cdflib.cdfepoch.to_datetime(cdf.varget('Epoch_state')).astype('datetime64[ns]').astype(np.int64) / 1e9
    position = np.asarray(cdf.varget('mms1_fgm_r_gsm_srvy_l2'), dtype=float) * 1000
    centers = range(1682329200, 1682329680, 60)  # 09:40 through 09:47 UTC, eight nonoverlapping nominal windows.
    rows = []
    for center in centers:
        window = (times >= center - 30) & (times < center + 30)
        valid = window & (flags == 0) & np.isfinite(b).all(axis=1)
        valid &= (np.abs(b[:, :3]) <= 17000).all(axis=1) & (b[:, 3] >= 0) & (b[:, 3] <= 17000)
        sample_times = times[valid]
        if len(sample_times) < 900 or len(sample_times) != int(window.sum()) or sample_times[0] > center - 29.9 or sample_times[-1] < center + 29.9 or np.max(np.diff(sample_times)) > .2:
            raise ValueError('Incomplete flag-zero FGM comparison window')
        bracket = np.searchsorted(pt, center)
        if bracket == 0 or bracket >= len(pt) or pt[bracket] - pt[bracket - 1] > 31:
            raise ValueError('Definitive ephemeris gap')
        p = np.array([np.interp(center, pt, position[:, k]) for k in range(3)])
        mean = b[valid, :3].mean(axis=0) * 1e-9
        local = lambda v: (v[[0, 2, 1]] * [-1, 1, 1]).tolist()
        rows.append({'time_s': center, 'position_m': local(p), 'valid': True,
                     'observed': dict(zip(['bx', 'by', 'bz'], local(mean))),
                     'source_sample_count': int(window.sum()), 'valid_sample_count': int(valid.sum()),
                     'b_gsm_std_nt': b[valid, :3].std(axis=0).tolist()})
    result = {'schema': 'solar-wind-observations/1', 'metadata': {
        'event_id': '2023-04-24', 'title': 'MMS1 FGM · 09:40–09:47 UTC',
        'coordinate': 'LOCAL_SUN_MINUS_X_NORTH_PLUS_Y', 'units': 'SI', 'time_basis': 'UTC',
        'source_url': 'https://lasp.colorado.edu/mms/sdc/public/files/api/v1/download/science?file=' + NAME,
        'source_sha256': SHA, 'hash_scope': 'Complete original definitive MMS1 FGM CDF bytes',
        'sampling_method': 'Original flag-zero, finite, valid-range vectors averaged over [center-30,center+30) seconds; total field is magnitude of vector mean. Definitive 30-second position is linearly interpolated at center.',
        'window_half_width_s': 30, 'limitations': 'Eight magnetic windows from a short interval; not a storm-wide score. FPI plasma quality not validated here, so density/speed accuracy is not scored.'}, 'rows': rows}
    target = ROOT / 'assets/research/event-observations-20230424.json'
    target.write_text(json.dumps(result, ensure_ascii=False, separators=(',', ':'), allow_nan=False), encoding='utf-8')
    print(json.dumps({'windows': len(rows), 'flag_zero_counts': [r['valid_sample_count'] for r in rows],
                      'first_utc': dt.datetime.fromtimestamp(rows[0]['time_s'], dt.timezone.utc).isoformat()}, ensure_ascii=False))


if __name__ == '__main__':
    extract()
