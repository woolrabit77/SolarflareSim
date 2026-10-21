"""Convert the audited three-frame GAMERA HTTP-range selection for display.

Original curvilinear hexahedra are searched, never treated as Cartesian cells.
The displayed regular grid uses original cell-constant values; quantitative
MMS comparisons use extract-matched-event.py and never this display grid.
"""
from __future__ import annotations

import argparse
import datetime as dt
import importlib.util
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / '.runtime/python-libs'))
spec = importlib.util.spec_from_file_location('matched_extract', Path(__file__).with_name('extract-matched-event.py'))
matched = importlib.util.module_from_spec(spec)
spec.loader.exec_module(matched)

import numpy as np
from scipy.spatial import cKDTree
from spacepy.coordinates import Coords
from spacepy.time import Ticktock

RE = matched.RE
MU0 = 1.25663706212e-6
NAMES = ['D', 'P', 'Vx', 'Vy', 'Vz', 'Bx', 'By', 'Bz']


def load_mesh(raw):
    corners, field_parts = [], {step: {name: [] for name in NAMES} for step in [1, 10, 20]}
    paths = sorted((raw / 'gamera-2023-selected').glob('*.npz'))
    if len(paths) != 16:
        raise ValueError('All sixteen original spatial partitions are required')
    for path in paths:
        with np.load(path) as data:
            xyz = [data[key].astype(np.float64) for key in ['X', 'Y', 'Z']]
            shape = np.array(xyz[0].shape) - 1
            corners.append(np.stack([np.stack([a[s[0]:s[0] + shape[0], s[1]:s[1] + shape[1],
                                                    s[2]:s[2] + shape[2]] for a in xyz], axis=-1)
                                       for s in matched.SIGNS], axis=-2).reshape(-1, 8, 3))
            for step in field_parts:
                for name in NAMES:
                    field_parts[step][name].append(data[f'Step{step}_{name}'].reshape(-1))
    return np.concatenate(corners), {step: {key: np.concatenate(value) for key, value in fields.items()}
                                      for step, fields in field_parts.items()}


def invert_many(corners, points):
    uvw = np.full((len(points), 3), .5)
    residual = np.full(len(points), np.inf)
    usable = np.ones(len(points), dtype=bool)
    for _ in range(15):
        factors = np.where(matched.SIGNS[None, :, :], uvw[:, None, :], 1 - uvw[:, None, :])
        weights = factors.prod(axis=2)
        error = np.einsum('nv,nvc->nc', weights, corners) - points
        residual = np.linalg.norm(error, axis=1)
        active = usable & (residual >= 1e-10)
        if not active.any():
            break
        derivative = np.stack([np.where(matched.SIGNS[:, k], 1., -1.)[None, :] *
                               np.delete(factors[active], k, axis=2).prod(axis=2)
                               for k in range(3)], axis=-1)
        jacobian = np.einsum('nvc,nvk->nck', corners[active], derivative)
        solvable = np.abs(np.linalg.det(jacobian)) > 1e-14
        ids = np.flatnonzero(active)
        usable[ids[~solvable]] = False
        if solvable.any():
            delta = np.linalg.solve(jacobian[solvable], error[ids[solvable], :, None])[..., 0]
            uvw[ids[solvable]] -= delta
        usable &= np.isfinite(uvw).all(axis=1) & (np.max(np.abs(uvw), axis=1) < 100)
    factors = np.where(matched.SIGNS[None, :, :], uvw[:, None, :], 1 - uvw[:, None, :])
    residual = np.linalg.norm(np.einsum('nv,nvc->nc', factors.prod(axis=2), corners) - points, axis=1)
    return usable & (residual < 1e-7) & (uvw.min(axis=1) >= -1e-7) & (uvw.max(axis=1) <= 1 + 1e-7)


def containing_cells(points, corners, tree, low, high):
    """Nearest centers propose candidates only; a complete AABB fallback resolves misses."""
    selection = np.full(len(points), -1, dtype=np.int64)
    outside_inner = np.linalg.norm(points, axis=1) >= 2.0
    indices = np.flatnonzero(outside_inner)
    _, nearest = tree.query(points[indices], k=24)
    for rank in range(nearest.shape[1]):
        pending = selection[indices] < 0
        if not pending.any():
            break
        candidate = nearest[pending, rank]
        targets = indices[pending]
        in_box = ((points[targets] >= low[candidate] - 1e-7) & (points[targets] <= high[candidate] + 1e-7)).all(axis=1)
        candidate, targets = candidate[in_box], targets[in_box]
        if not len(targets):
            continue
        inside = invert_many(corners[candidate], points[targets])
        selection[targets[inside]] = candidate[inside]
    unresolved = np.flatnonzero(outside_inner & (selection < 0))
    for index in unresolved:
        point = points[index]
        candidates = np.flatnonzero(((point >= low - 1e-7) & (point <= high + 1e-7)).all(axis=1))
        for candidate in candidates:
            if matched.inverse_hex(corners[candidate], point) is not None:
                selection[index] = candidate
                break
    return selection, len(unresolved)


def derived_current(b, valid, spacing):
    """Diagnostic curl of displayed B, not an original GAMERA current dataset."""
    dx, dy, dz = spacing
    dbx_dz, dbx_dy, _ = np.gradient(b[..., 0], dz, dy, dx, edge_order=1)
    dby_dz, _, dby_dx = np.gradient(b[..., 1], dz, dy, dx, edge_order=1)
    _, dbz_dy, dbz_dx = np.gradient(b[..., 2], dz, dy, dx, edge_order=1)
    current = np.stack([dbz_dy - dby_dz, dbx_dz - dbz_dx, dby_dx - dbx_dy], axis=-1) / MU0
    trusted = valid.copy()
    for axis in range(3):
        trusted &= np.roll(valid, 1, axis=axis) & np.roll(valid, -1, axis=axis)
        first = [slice(None)] * 3; last = first.copy(); first[axis] = 0; last[axis] = -1
        trusted[tuple(first)] = False; trusted[tuple(last)] = False
    current[~trusted] = 0.0
    return current, trusted


def convert(raw, output):
    # Source hashes do not authenticate a separate mutable NPZ. Recreate caches
    # from the audited original partial HDF5 bodies before reading any geometry.
    matched.rebuild_selection(raw)
    index_path = raw / 'gamera-2023-selected/selected-index.json'
    index = matched.load(index_path)
    # Verify that every staged NPZ can be traced to an audited partial HDF5 body.
    for source in index['files']:
        tag = source['file']['key'].replace('.gam.h5', '')
        provenance = matched.load(raw / 'gamera-2023-selected' / (tag + '.ranges.json'))
        if matched.sha(raw / 'gamera-2023-selected' / (tag + '.multipart')) != provenance['sha256_multipart']:
            raise ValueError('Audited partial HDF5 source changed')
    corners, fields = load_mesh(raw)
    low, high = corners.min(axis=1), corners.max(axis=1)
    tree = cKDTree(corners.mean(axis=1))
    axes = [np.linspace(-24, 40, 49) * RE, np.linspace(-20, 20, 33) * RE,
            np.linspace(-10, 10, 17) * RE]
    z, y, x = np.meshgrid(axes[2], axes[1], axes[0], indexing='ij')
    local = np.stack([x, y, z], axis=-1).reshape(-1, 3)
    gsm = np.asarray(matched.local(local)) / RE
    shape = x.shape
    frames = []
    for step in [1, 10, 20]:
        source = index['files'][0]['steps'][f'Step#{step}']
        mjd = source['MJD']
        for partition in index['files']:
            if abs(partition['steps'][f'Step#{step}']['MJD'] - mjd) > 1e-10:
                raise ValueError('Asynchronous source partitions')
        stamp = (mjd - 40587) * 86400
        instant = dt.datetime.fromtimestamp(stamp, dt.timezone.utc).replace(tzinfo=None)
        rotation = Coords(np.eye(3), 'SM', 'car', use_irbem=False,
                          ticks=Ticktock([instant] * 3, 'UTC')).convert('GSM', 'car').data
        cells, fallbacks = containing_cells(gsm @ rotation.T, corners, tree, low, high)
        valid = cells >= 0
        values = {key: np.zeros(len(cells)) for key in ['n_m3', 'p_pa', 'ux', 'uy', 'uz', 'bx', 'by', 'bz']}
        values['n_m3'][valid] = fields[step]['D'][cells[valid]].astype(float) * 1e6
        values['p_pa'][valid] = fields[step]['P'][cells[valid]].astype(float) * 1e-9
        for source_prefix, target_prefix, scale in [('V', 'u', 1e3), ('B', 'b', 1e-9)]:
            sm_vectors = np.stack([fields[step][source_prefix + key][cells[valid]] for key in ['x', 'y', 'z']], axis=-1).astype(float)
            converted = np.asarray(matched.local(sm_vectors @ rotation)) * scale
            for k, component in enumerate(['x', 'y', 'z']):
                values[target_prefix + component][valid] = converted[:, k]
        valid &= np.isfinite(np.stack(list(values.values()), axis=-1)).all(axis=1)
        valid &= (values['n_m3'] >= 0) & (values['p_pa'] >= 0)
        b = np.stack([values['b' + key] for key in ['x', 'y', 'z']], axis=-1).reshape(*shape, 3)
        current, current_valid = derived_current(b, valid.reshape(shape), [a[1] - a[0] for a in axes])
        for k, key in enumerate(['jx', 'jy', 'jz']):
            values[key] = current[..., k].reshape(-1)
        for value in values.values():
            value[~valid] = 0.0
        frames.append({'time_s': stamp, 'valid': valid.tolist(),
                       'fields': {key: value.tolist() for key, value in values.items()},
                       'derived_current_valid': current_valid.reshape(-1).tolist(),
                       'source_step': step, 'source_mjd': mjd,
                       'complete_aabb_fallbacks': fallbacks,
                       'sm_to_gsm_row_matrix': rotation.tolist()})
        print(f'Source step {step}: {valid.sum()}/{len(valid)} covered original cells, {fallbacks} complete AABB fallbacks', flush=True)
    metadata = {'title': '2023-04-24 GAMERA 실제 3D MHD: 10:01·10:10·10:20 UTC',
                'source_url': 'https://doi.org/10.5281/zenodo.10479736',
                'source_sha256': matched.sha(index_path),
                'source_hash_scope': 'Audited HTTP-range selection index, not a complete original HDF5 hash; per-body and per-range SHA256 retained in raw provenance',
                'source_revision': 'Zenodo10479736; recorded solver git4193cb7d',
                'coordinate': matched.COORDINATE, 'units': 'SI', 'time_basis': 'UTC',
                'radius_m': RE, 'inner_boundary_rp': 2.0, 'body_name': 'Earth',
                'event_id': matched.EVENT, 'solver': 'GAMERA-REMIX ideal 3D MHD',
                'source_coordinate': 'SM', 'sampling_method': 'Original curvilinear containing hexahedron, inverse trilinear mapping, piecewise-constant cell values. Nearest centers are candidate proposals only, with complete AABB fallback. Display-grid interpolation is not used for MMS comparison.',
                'limitations': '3개 실제 저장 프레임만 재생한다. 원 3D MHD의 압축·자기꼬리 및 U/B를 표시하며 새 태양풍 입력으로 원 해석을 재실행하지 않는다. 짧은 사전 조건화·IMF Bx 회귀 수정·RCM 미결합으로 전체 폭풍 동역학을 대표하지 않는다. 현재밀도 J는 원 GAMERA 출력이 아니라 표시 격자 B의 curl/μ0 진단값이다. derived_current_valid=false인 점의 J=0은 결측용 자리표시이며 실측 0이 아니다. 표시 격자는 원 해석기의 수렴/divB를 보존하지 않는다. 원 전체 HDF5 해시 독립 검증 없이 부분 바이트 해시만 보존한다.',
                'derived_fields': ['jx', 'jy', 'jz'],
                'derived_field_method': 'J=curl(B_display)/mu0, finite differences, diagnostics only; derived_current_valid mask excludes edges and missing neighbors',
                'paper_url': 'https://doi.org/10.1029/2024GL108311',
                'credit': 'Brandon Burkholder (2024), GAMERA Global MHD April 2023 storm data, Zenodo10479736',
                'license': 'CC-BY-4.0', 'observation_comparison_asset': 'matched-20230424.json'}
    matched.save({'schema': 'solar-wind-research/1', 'kind': 'mhd', 'metadata': metadata,
                  'axes_m': [axis.tolist() for axis in axes], 'frames': frames}, output)
    print(f'Wrote actual three-frame volume {output}', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--raw-root', type=Path, default=ROOT / '.runtime/matched-event-raw')
    parser.add_argument('--output', type=Path, default=ROOT / 'assets/research/mhd-20230424.json')
    args = parser.parse_args()
    convert(args.raw_root, args.output)
