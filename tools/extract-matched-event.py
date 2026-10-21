"""Reproduce the 2023-04-24 MMS1/GAMERA comparison from staged original data.

This is offline by default. --fetch-point-ranges permits a bounded HTTP Range
request for missing original-cell magnetic values, never a full HDF5 download.
Requires the staged CDF, Zenodo record, HDF5 layout manifests, selected original
geometry NPZ files, cdflib, h5py and SpacePy in .runtime/python-libs.
No fit, time-shift optimization, observed-value assimilation or fake samples.
"""
from __future__ import annotations

import argparse
import bisect
import datetime as dt
import hashlib
import io
import itertools
import json
import os
from pathlib import Path
import re
import sys
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / '.runtime/python-libs'))
os.environ.setdefault('SPACEPY', str(ROOT / '.runtime/spacepy'))
Path(os.environ['SPACEPY']).mkdir(parents=True, exist_ok=True)

import cdflib
import h5py
import numpy as np
from spacepy.coordinates import Coords
from spacepy.time import Ticktock

RE = 6_378_100.0  # GAMERA EARTH normalization, not the 6371.2 km IGRF radius.
EVENT = '2023-04-24'
CDF_NAME = 'mms1_fgm_srvy_l2_20230424_v5.399.0.cdf'
CDF_SHA = '5df63869ee056b69aa1c94e837b4859ddf0e5c852cf4bd5f2441944552ef84e3'
COORDINATE = 'LOCAL_SUN_MINUS_X_NORTH_PLUS_Y'
SIGNS = np.array(list(itertools.product([0, 1], repeat=3)))


def sha(path):
    h = hashlib.sha256()
    with Path(path).open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(block)
    return h.hexdigest()


def load(path):
    return json.loads(Path(path).read_text(encoding='utf-8'))


def save(value, path):
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(json.dumps(value, ensure_ascii=False, separators=(',', ':'),
                                    allow_nan=False), encoding='utf-8')


def local(vector):
    vector = np.asarray(vector, dtype=np.float64)
    return (vector[..., [0, 2, 1]] * [-1.0, 1.0, 1.0]).tolist()


def observations(raw, steps):
    """Flag0-only component means; native definitive 30s ephemeris interpolation."""
    path = raw / CDF_NAME
    if sha(path) != CDF_SHA:
        raise ValueError('Pinned complete MMS CDF SHA256 mismatch')
    cdf = cdflib.CDF(path)
    if cdf.globalattsget()['Logical_source'] != ['mms1_fgm_srvy_l2']:
        raise ValueError('Unexpected instrument/product')
    for variable, unit, coord in [('mms1_fgm_b_gsm_srvy_l2', 'nT', 'GSM'),
                                 ('mms1_fgm_r_gsm_srvy_l2', 'km', 'GSM')]:
        attributes = cdf.varattsget(variable)
        if attributes['UNITS'] != unit or attributes['COORDINATE_SYSTEM'] != coord:
            raise ValueError('Source units/coordinates changed')
    times = cdflib.cdfepoch.to_datetime(cdf.varget('Epoch')).astype('datetime64[ns]').astype(np.int64) / 1e9
    b = cdf.varget('mms1_fgm_b_gsm_srvy_l2').astype(np.float64)
    flags = cdf.varget('mms1_fgm_flag_srvy_l2')
    position_times = cdflib.cdfepoch.to_datetime(cdf.varget('Epoch_state')).astype('datetime64[ns]').astype(np.int64) / 1e9
    positions = cdf.varget('mms1_fgm_r_gsm_srvy_l2').astype(np.float64)
    rows = []
    for step, source in sorted(steps.items(), key=lambda pair: int(pair[0])):
        stamp = (source['MJD'] - 40587.0) * 86400.0
        window = (times >= stamp - 30.0) & (times < stamp + 30.0)
        valid = window & (flags == 0) & np.isfinite(b).all(axis=1)
        valid &= (np.abs(b[:, :3]) <= 17000).all(axis=1) & (b[:, 3] >= 0) & (b[:, 3] <= 17000)
        if not valid.any() or stamp < position_times[0] or stamp > position_times[-1]:
            raise ValueError('No valid magnetic mean or definitive ephemeris coverage')
        bracket = np.searchsorted(position_times, stamp)
        if bracket == 0 or bracket >= len(position_times) or position_times[bracket] - position_times[bracket - 1] > 31:
            raise ValueError('Ephemeris gap: refusing interpolation')
        position = np.array([np.interp(stamp, position_times, positions[:, k]) for k in range(3)]) * 1000.0
        if not np.isfinite(position).all() or np.max(np.abs(position)) > 1e9:
            raise ValueError('Invalid definitive ephemeris')
        instant = dt.datetime.fromtimestamp(stamp, dt.timezone.utc)
        matrix = Coords(np.eye(3), 'SM', 'car', use_irbem=False,
                        ticks=Ticktock([instant.replace(tzinfo=None)] * 3, 'UTC')).convert('GSM', 'car').data
        rows.append({'step': int(step), 'utc_s': stamp, 'utc': instant.isoformat(),
                     'source_sample_count': int(window.sum()), 'valid_sample_count': int(valid.sum()),
                     'b_gsm_nt': np.mean(b[valid, :3], axis=0).tolist(),
                     'b_gsm_std_nt': np.std(b[valid, :3], axis=0).tolist(),
                     'r_gsm_m': position.tolist(), 'r_sm_re': ((position / RE) @ matrix.T).tolist(),
                     'sm_to_gsm_row_matrix': matrix.tolist()})
    return rows


def inverse_hex(corners, point):
    uvw = np.full(3, 0.5)
    for _ in range(15):
        factors = np.where(SIGNS, uvw, 1 - uvw)
        weights = factors.prod(axis=1)
        residual = weights @ corners - point
        if np.linalg.norm(residual) < 1e-10:
            break
        derivative = np.array([np.where(SIGNS[:, k], 1., -1.) *
                               np.delete(factors, k, axis=1).prod(axis=1)
                               for k in range(3)]).T
        try:
            uvw -= np.linalg.solve(corners.T @ derivative, residual)
        except np.linalg.LinAlgError:
            return None
    if np.linalg.norm(residual) < 1e-7 and np.min(uvw) >= -1e-7 and np.max(uvw) <= 1 + 1e-7:
        return uvw, float(np.linalg.norm(residual))
    return None


def locate_cells(raw, rows):
    """Complete source-cell AABB search followed by actual hexahedron inversion."""
    candidates = [[] for _ in rows]
    for path in sorted((raw / 'gamera-2023-selected').glob('*.npz')):
        with np.load(path) as data:
            xyz = [data[key].astype(np.float64) for key in ['X', 'Y', 'Z']]
        shape = np.array(xyz[0].shape) - 1
        corners = np.stack([np.stack([a[s[0]:s[0] + shape[0], s[1]:s[1] + shape[1],
                                         s[2]:s[2] + shape[2]] for a in xyz], axis=-1)
                            for s in SIGNS], axis=-2).reshape(-1, 8, 3)
        lo, hi = corners.min(axis=1), corners.max(axis=1)
        for ri, row in enumerate(rows):
            point = np.array(row['r_sm_re'])
            indices = np.flatnonzero(((point >= lo - 1e-7) & (point <= hi + 1e-7)).all(axis=1))
            for index in indices:
                mapped = inverse_hex(corners[index], point)
                if mapped is not None:
                    candidates[ri].append({'source_partition': path.stem,
                                           'cell_raw_kji': list(map(int, np.unravel_index(index, shape))),
                                           'cell_flat_c_index': int(index),
                                           'cell_shape_raw_kji': shape.tolist(),
                                           'local_hex_uvw': mapped[0].tolist(),
                                           'inverse_mapping_residual_re': mapped[1]})
    for row, found in zip(rows, candidates):
        if len(found) != 1:
            raise ValueError(f'Expected exactly one containing source cell at step {row["step"]}; got {len(found)}')
        row['source_cell'] = found[0]


class RangeFile(io.RawIOBase):
    """Read only audited downloaded source ranges; absent bytes always fail."""
    def __init__(self, body, provenance):
        self.body, self.provenance, self.position = body, provenance, 0
        self.ranges = provenance['ranges']
        self.starts = [part['start'] for part in self.ranges]

    def readable(self): return True
    def seekable(self): return True
    def tell(self): return self.position

    def seek(self, value, whence=0):
        self.position = value if whence == 0 else self.position + value if whence == 1 else self.provenance['file']['size'] + value
        return self.position

    def readinto(self, target):
        data = self.read(len(target)); target[:len(data)] = data
        return len(data)

    def read(self, count=-1):
        count = self.provenance['file']['size'] - self.position if count < 0 else count
        result = bytearray()
        while count:
            i = bisect.bisect_right(self.starts, self.position) - 1
            if i < 0 or self.position > self.ranges[i]['end']:
                raise ValueError(f'Original byte range not available: {self.position}')
            part = self.ranges[i]
            take = min(count, part['end'] - self.position + 1)
            offset = part['offset_in_multipart'] + self.position - part['start']
            result.extend(self.body[offset:offset + take]); self.position += take; count -= take
        return bytes(result)


def original_fields(raw, rows, layout, permit_fetch=False):
    partitions = {row['source_cell']['source_partition'] for row in rows}
    if len(partitions) != 1:
        raise ValueError('This pinned event extraction expects one original partition')
    original = next(source for source in load(raw / 'zenodo-10479736.json')['files']
                    if source['key'] == next(iter(partitions)) + '.gam.h5')
    provenance_path = raw / 'mms1-gamera-observer-ranges.json'
    body_path = raw / 'mms1-gamera-observer-ranges.multipart'
    if not provenance_path.exists() or not body_path.exists():
        if not permit_fetch:
            raise ValueError('Missing source point ranges. Stage them or pass --fetch-point-ranges')
        ranges = [(k * 65536, min(k * 65536 + 65535, original['size'] - 1))
                  for k in layout['metadata_blocks_used']]
        for row in rows:
            for source in layout['steps'][str(row['step'])]['fields'].values():
                start = source['offset'] + 4 * row['source_cell']['cell_flat_c_index']
                ranges.append((start, start + 3))
        merged = []
        for start, stop in sorted(ranges):
            if merged and start <= merged[-1][1] + 1:
                merged[-1] = (merged[-1][0], max(stop, merged[-1][1]))
            else:
                merged.append((start, stop))
        request = urllib.request.Request(original['links']['self'] + '?matched_event_point=1',
                                         headers={'Range': 'bytes=' + ','.join(f'{a}-{b}' for a, b in merged)})
        with urllib.request.urlopen(request, timeout=45) as response:
            if response.status != 206:
                raise ValueError('Range request refused; never downloading complete HDF5')
            body = response.read(7_000_000)
        parts = []
        pattern = rb'\n--EOSMULTIPARTBOUNDARY\nContent-Type:[^\n]+\nContent-Range: bytes (\d+)-(\d+)/(\d+)\n\n'
        for match in re.finditer(pattern, body):
            start, stop, total = map(int, match.groups())
            data = body[match.end():match.end() + stop - start + 1]
            if total != original['size'] or len(data) != stop - start + 1:
                raise ValueError('Changed/truncated original source')
            parts.append({'start': start, 'end': stop, 'offset_in_multipart': match.end(),
                          'byte_count': len(data), 'sha256': hashlib.sha256(data).hexdigest()})
        if [(part['start'], part['end']) for part in parts] != merged:
            raise ValueError('Returned multipart byte ranges differ from request')
        body_path.write_bytes(body)
        save({'file': original, 'url': request.full_url, 'download_bytes': len(body),
              'sha256_multipart': hashlib.sha256(body).hexdigest(), 'ranges': parts,
              'hash_scope': 'Downloaded partial HTTP body and each original byte range; complete HDF5 hash not independently verified'}, provenance_path)
    provenance = load(provenance_path); body = body_path.read_bytes()
    if provenance['file']['key'] != original['key'] or provenance['file']['size'] != original['size']:
        raise ValueError('Cached point ranges belong to a different original partition')
    if hashlib.sha256(body).hexdigest() != provenance['sha256_multipart']:
        raise ValueError('Partial source body SHA256 mismatch')
    for part in provenance['ranges']:
        a = part['offset_in_multipart']; data = body[a:a + part['byte_count']]
        if hashlib.sha256(data).hexdigest() != part['sha256']:
            raise ValueError('Original source range SHA256 mismatch')
    with h5py.File(RangeFile(body, provenance), 'r') as source:
        for row in rows:
            group = source['Step#' + str(row['step'])]
            if abs(float(group.attrs['MJD']) - layout['steps'][str(row['step'])]['MJD']) > 1e-10:
                raise ValueError('Source field timestamp mismatch')
            magnetic = []
            for component in ['Bx', 'By', 'Bz']:
                field = group[component]
                expected = layout['steps'][str(row['step'])]['fields'][component]
                if field.attrs['Units'] != b'nT' or field.id.get_offset() != expected['offset'] or list(field.shape) != expected['shape']:
                    raise ValueError('Unexpected original HDF5 magnetic layout')
                magnetic.append(float(field[tuple(row['source_cell']['cell_raw_kji'])]))
            row['model_b_sm_nt'] = magnetic
            row['model_b_gsm_nt'] = (np.asarray(magnetic) @ np.asarray(row['sm_to_gsm_row_matrix'])).tolist()
    return provenance


def rebuild_selection(raw):
    """Recreate every NPZ from audited bytes; existing caches are never trusted.

    Shared entry gate for both scientific converters. Auditing a source body
    alone does not authenticate a separately stored NPZ, so even an existing
    NPZ must be overwritten before any geometry or field is consumed.
    """
    directory = raw / 'gamera-2023-selected'
    manifests = sorted(directory.glob('*.ranges.json'))
    if len(manifests) != 16:
        raise ValueError('Sixteen original partial HDF5 provenance manifests required')
    for path in manifests:
        provenance = load(path)
        tag = provenance['file']['key'].replace('.gam.h5', '')
        body = (directory / (tag + '.multipart')).read_bytes()
        if hashlib.sha256(body).hexdigest() != provenance['sha256_multipart']:
            raise ValueError('Original partial HDF5 SHA256 mismatch')
        arrays = {}
        with h5py.File(RangeFile(body, provenance), 'r') as source:
            for key in ['X', 'Y', 'Z']:
                arrays[key] = source[key][:]
            for step in [1, 10, 20]:
                for key in ['D', 'P', 'Vx', 'Vy', 'Vz', 'Bx', 'By', 'Bz']:
                    arrays[f'Step{step}_{key}'] = source[f'Step#{step}/{key}'][:]
        np.savez_compressed(directory / (tag + '.npz'), **arrays)
    print('Rebuilt sixteen derived caches from original partial HDF5 bytes')


def extract(raw, output, permit_fetch=False):
    rebuild_selection(raw)
    layout = load(raw / 'gamera-2023-observer-layout.json')
    rows = observations(raw, layout['steps'])
    locate_cells(raw, rows)
    provenance = original_fields(raw, rows, layout, permit_fetch)
    limitations = ('이 비교는 2023-04-24 동일 사건의 MMS1 위치에서 추출한 GAMERA 원 셀 B와 실제 FGM B만 비교한다. '
                   'GAMERA는 짧은 사전 조건화, IMF Bx 회귀 수정, ring-current/RCM 미결합을 사용한 사건 기반 실험이며 전체 폭풍 동역학을 대표하지 않는다. '
                   'MMS FPI 이온 밀도·속도는 해당 구간 errorflags=64(높은 sonic Mach)로 엄격한 품질 필터에서 제외되며 0으로 대체하지 않는다. '
                   'MHD 셀 값은 공간상 구간 상수이고 관측은 실제 저장 시각 중심 60초 평균이다. 미세 kinetic 구조, 위성 차폐·위도별 침적 정확도 검증이 아니다. '
                   '원 전체 HDF5의 해시는 독립 검증하지 않았으며 내려받은 부분 바이트와 CDF 전체의 SHA256만 검증했다.')
    metadata = {'event_id': EVENT, 'title': '2023-04-24 MMS1–GAMERA 동일 사건 비교',
                'coordinate': COORDINATE, 'units': 'SI', 'time_basis': 'UTC',
                'max_time_difference_s': 0.001,
                'sampling_method': 'Actual HDF5 MJD; original containing trilinear hexahedron inverse mapping; piecewise-constant cell B; SpacePy0.7.0 SM-to-GSM then proper (-X,Z,Y) rotation; flag0 FGM component mean within +/-30 s; native definitive 30 s r_GSM linear interpolation without extrapolation; no fitted lag.',
                'limitations': limitations,
                'observation': {'event_id': EVENT, 'source_url': 'https://lasp.colorado.edu/mms/sdc/public/files/api/v1/download/science?file=' + CDF_NAME,
                                'source_sha256': CDF_SHA, 'hash_scope': 'Entire original 87,063,134-byte FGM L2 CDF',
                                'spacecraft': 'MMS1', 'instrument': 'FGM', 'version': '5.399.0',
                                'coordinate': 'GSM', 'source_units': 'nT; km', 'quality_policy': 'FGM flag exactly zero, finite and inside source VALIDMIN/MAX'},
                'model': {'event_id': EVENT, 'source_url': 'https://doi.org/10.5281/zenodo.10479736',
                          'source_sha256': provenance['sha256_multipart'],
                          'hash_scope': provenance['hash_scope'], 'source_original_file': provenance['file']['key'],
                          'source_original_advertised_checksum': provenance['file']['checksum'],
                          'full_original_checksum_verified': False, 'solver': 'GAMERA-REMIX ideal 3D MHD',
                          'source_git_hash': '4193cb7d', 'coordinate': 'SM', 'radius_m': RE,
                          'magnetic_field': 'Total field, background already included',
                          'paper_url': 'https://doi.org/10.1029/2024GL108311',
                          'license': 'CC-BY-4.0'},
                'missing_observed_quantities': ['n_m3', 'ux', 'uy', 'uz'],
                'source_range_provenance': provenance,
                'reproduction_command': 'python tools/extract-matched-event.py --raw-root .runtime/matched-event-raw --output assets/research/matched-20230424.json'}
    paired = []
    for row in rows:
        observed = local(np.asarray(row['b_gsm_nt']) * 1e-9)
        modeled = local(np.asarray(row['model_b_gsm_nt']) * 1e-9)
        paired.append({'time_s': row['utc_s'], 'field_time_s': row['utc_s'], 'valid': True,
                       'position_m': local(row['r_gsm_m']),
                       'observed': dict(zip(['bx', 'by', 'bz'], observed)),
                       'modeled': dict(zip(['bx', 'by', 'bz'], modeled)),
                       'source_step': row['step'], 'source_cell': row['source_cell'],
                       'observation_window_s': [row['utc_s'] - 30, row['utc_s'] + 30],
                       'source_sample_count': row['source_sample_count'], 'valid_sample_count': row['valid_sample_count'],
                       'observation_component_std_nt_gsm': row['b_gsm_std_nt'],
                       'sm_to_gsm_row_matrix': row['sm_to_gsm_row_matrix']})
    save({'schema': 'solar-wind-match/1', 'metadata': metadata, 'rows': paired}, output)
    print(f'Wrote {len(paired)} actual matched magnetic pairs to {output}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--raw-root', type=Path, default=ROOT / '.runtime/matched-event-raw')
    parser.add_argument('--output', type=Path, default=ROOT / 'assets/research/matched-20230424.json')
    parser.add_argument('--fetch-point-ranges', action='store_true')
    parser.add_argument('--rebuild-selection', action='store_true',
                        help='Compatibility flag: both converters now always recreate NPZ caches from audited original partial HDF5 bodies')
    arguments = parser.parse_args()
    extract(arguments.raw_root, arguments.output, arguments.fetch_point_ranges)
