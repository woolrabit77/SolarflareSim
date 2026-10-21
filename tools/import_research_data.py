"""Offline scientific-data conversion. No solver or invented observations.

Run with workspace .runtime/python-libs (numpy, scipy, cdflib installed there).
Raw files stay outside exported assets; every converted dataset carries provenance.
"""
from __future__ import annotations
import argparse, datetime as dt, gzip, hashlib, json, pathlib, re, struct, sys
import urllib.request, zlib

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / '.runtime/python-libs'))
import numpy as np

RE = 6.371e6
MP = 1.67262192369e-27
AMU = 1.66053906660e-27
MU0 = 1.25663706212e-6
REV = '7a1c437369a600bd248bcf8846b66b286e7109c1'
MIRROR = f'https://raw.githubusercontent.com/SWMFsoftware/SWMF_data/{REV}/'
MHD_URL = 'https://zenodo.org/api/records/4628624/files/updata.zip/content'


def utc(value):
    return dt.datetime.fromisoformat(value.replace('Z', '+00:00')).timestamp()


def rotation(v):
    """Proper rotation, determinant +1: GSM -> local (-X,Z,Y)."""
    a = np.asarray(v, dtype=np.float64)
    return a[..., [0, 2, 1]] * [-1, 1, 1]


def sha(path):
    h = hashlib.sha256()
    with pathlib.Path(path).open('rb') as f:
        for part in iter(lambda: f.read(1024 * 1024), b''):
            h.update(part)
    return h.hexdigest()


def save(data, path):
    p = pathlib.Path(path)
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(json.dumps(data, ensure_ascii=False, separators=(',', ':'), allow_nan=False), encoding='utf-8')
    print('Converted', p.name, p.stat().st_size, flush=True)


def download(url, path):
    path = pathlib.Path(path)
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        temporary = path.with_suffix(path.suffix + '.partial')
        with urllib.request.urlopen(url, timeout=45) as r, temporary.open('wb') as f:
            while part := r.read(1024 * 1024):
                f.write(part)
        temporary.replace(path)
    return path


def get_range(first, last):
    request = urllib.request.Request(MHD_URL, headers={'Range': f'bytes={first}-{last}'})
    with urllib.request.urlopen(request, timeout=60) as response:
        if response.status != 206 or not response.headers.get('Content-Range', '').startswith(f'bytes {first}-'):
            raise ValueError('Server did not honor the bounded ZIP range; refusing full archive download')
        result = response.read(last - first + 2)
    if len(result) != last - first + 1:
        raise ValueError('Truncated or oversized ZIP range')
    return result


def fetch_mhd(raw):
    """Extract one actual 3D case using ZIP ranges, preserving CRC and raw SHA256."""
    out = raw / 'gong2021-765ka.dat'
    if out.exists():
        return out
    # Fixed published archive: metadata downloaded alongside it for audit.
    size = 2027501833
    tail = get_range(size - 65558, size - 1)
    end = tail.rfind(b'PK\x05\x06')
    directory = struct.unpack_from('<4s4H2LH', tail, end)
    offset = directory[6] - (size - len(tail))
    selected = None
    for _ in range(directory[4]):
        h = struct.unpack_from('<4s6H3L5H2L', tail, offset)
        nl, el, cl = h[10:13]
        name = tail[offset+46:offset+46+nl].decode('utf-8')
        if name == 'updata/mgt-3d-simu/765.0/3d__mhd_2_n00100000.dat':
            selected = (h, name)
        offset += 46 + nl + el + cl
    if selected is None:
        raise ValueError('Expected case absent from published archive')
    h, member = selected
    start, compressed_size, expected_crc, expected_size = h[16], h[8], h[7], h[9]
    header = get_range(start, start + 77)
    local = struct.unpack_from('<4s5H3L2H', header)
    payload_start = start + 30 + local[-2] + local[-1]
    packed = get_range(payload_start, payload_start + compressed_size - 1)
    decoder = zlib.decompressobj(-15)
    crc, written = 0, 0
    temporary = out.with_suffix('.partial')
    with temporary.open('wb') as f:
        for i in range(0, len(packed), 1024 * 1024):
            part = decoder.decompress(packed[i:i+1024*1024])
            crc = zlib.crc32(part, crc)
            written += len(part)
            f.write(part)
        part = decoder.flush()
        crc = zlib.crc32(part, crc)
        written += len(part)
        f.write(part)
    if written != expected_size or crc != expected_crc or not decoder.eof:
        raise ValueError('ZIP CRC/size failure')
    temporary.replace(out)
    save({'url': MHD_URL, 'doi': '10.5281/zenodo.4628624', 'member': member,
          'member_crc32': f'{crc:08x}', 'member_sha256': sha(out), 'case_ka': 765.0,
          'license': 'CC-BY-4.0', 'credit': 'Gong, Yu, Cao, Wei, Gao, Li, Zhang (2021/2022)'}, raw / 'mhd-provenance.json')
    return out


def omni_mirror(path, start, stop):
    """Documented T05 OMNI subset: B vector and scalar speed only.

    Do not silently identify transverse velocity coordinates or supply them to a solver.
    The repository subset is not the full CDF quality/spacecraft record.
    """
    rows = []
    with gzip.open(path, 'rt', encoding='ascii') as f:
        for line in f:
            v = np.fromstring(line, sep=' ')
            if len(v) < 15:
                continue
            stamp = (dt.datetime(int(v[0]), 1, 1, tzinfo=dt.timezone.utc)
                     + dt.timedelta(days=int(v[1])-1, hours=int(v[2]), minutes=int(v[3])))
            t = stamp.timestamp()
            if start <= t <= stop:
                imf_flag,sw_flag=int(v[13]),int(v[14])
                valid = bool(imf_flag==1 and sw_flag==1 and np.isfinite(v[:12]).all() and np.max(np.abs(v[4:7])) < 999
                             and np.max(np.abs(v[7:10])) < 9999 and 0 < v[10] < 999 and 0 < v[11] < 9999999)
                rows.append({'utc_s': t, 'valid': valid, 'imf_flag':imf_flag,'sw_flag':sw_flag,
                             'quality': 'source flags 1/1; original CDF quality unavailable' if valid else 'source-interpolated or rejected flag; excluded from measured replay',
                             'n_m3': float(v[10]*1e6) if valid else None,
                             'speed_m_s': float(np.linalg.norm(v[7:10])*1e3) if valid else None,
                             'temperature_k': float(v[11]) if valid else None,
                             'b_t': rotation(v[4:7]*1e-9).tolist() if valid else None})
    lookup = {r['utc_s']: r for r in rows}
    rows = [lookup.get(float(t), {'utc_s':float(t),'valid':False,'quality':'absent in repository subset',
             'n_m3':None,'speed_m_s':None,'temperature_k':None,'b_t':None}) for t in np.arange(start,stop+1,300)]
    if not any(r['valid'] for r in rows):raise ValueError('No usable observations in selected event')
    result=observations(rows, path, 'OMNI 5-minute T05 repository subset', 300,
                        MIRROR + 'PT/AMPS/data/T05/2015_OMNI_5m_with_TS05_variables.dat.gz')
    result['metadata']['quality_policy']='IMF/SW source flags must both equal 1; interpolated flag 2 and unknown flags are missing, not measurements'
    result['metadata']['format_source']='https://raw.githubusercontent.com/SWMFsoftware/AMPS/65d14329b62bc07b7c92659690dc1c380bb5c198/src/interface/T05Interface.h'
    result['metadata']['velocity']='scalar magnitude from source GSE velocity; no inferred GSM transverse components'
    result['metadata']['usable_rows']=sum(r['valid'] for r in rows)
    result['metadata']['missing_rows']=len(rows)-result['metadata']['usable_rows']
    return result


def omni_cdf(path, start, stop):
    import cdflib
    cdf = cdflib.CDF(path)
    global_attrs = cdf.globalattsget()
    if 'omni_hro_1min' not in str(global_attrs.get('Logical_source','')).lower():
        raise ValueError('Expected OMNI_HRO_1MIN CDF product; time reference cannot be guessed')
    names = ['proton_density', 'flow_speed', 'T', 'BX_GSE', 'BY_GSM', 'BZ_GSM']
    stamps = cdflib.cdfepoch.to_datetime(cdf.varget('Epoch')).astype('datetime64[ms]').astype(np.int64) / 1000.0
    values, valid, original = {}, np.ones(len(stamps), dtype=bool), {}
    for name in names:
        a = np.asarray(cdf.varget(name), dtype=float)
        meta = cdf.varattsget(name)
        okay = np.isfinite(a)
        if 'FILLVAL' in meta: okay &= a != meta['FILLVAL']
        if 'VALIDMIN' in meta: okay &= a >= meta['VALIDMIN']
        if 'VALIDMAX' in meta: okay &= a <= meta['VALIDMAX']
        valid &= okay
        values[name] = a
        original[name] = {k: np.asarray(meta[k]).tolist() for k in ['UNITS', 'FILLVAL', 'VALIDMIN', 'VALIDMAX'] if k in meta}
    if any(str(original[n].get('UNITS', '')).lower() not in expected for n, expected in {
        'proton_density': ['n/cc', 'cm^-3', 'cm^{-3}', '#/cm^3'], 'flow_speed': ['km/s'],
        'T': ['k'], 'BX_GSE': ['nt'], 'BY_GSM': ['nt'], 'BZ_GSM': ['nt']}.items()):
        raise ValueError('Unrecognized CDF units: inspect metadata instead of guessing')
    valid &= (values['proton_density'] > 0) & (values['flow_speed'] > 0) & (values['T'] > 0)
    rows = []
    for i in np.flatnonzero((stamps >= start) & (stamps <= stop)):
        okay = bool(valid[i])
        rows.append({'utc_s': float(stamps[i]), 'valid': okay, 'quality': 'CDF fill and valid bounds',
                     'n_m3': float(values['proton_density'][i]*1e6) if okay else None,
                     'speed_m_s': float(values['flow_speed'][i]*1e3) if okay else None,
                     'temperature_k': float(values['T'][i]) if okay else None,
                     'b_t': rotation(np.asarray([values['BX_GSE'][i],values['BY_GSM'][i],values['BZ_GSM'][i]])*1e-9).tolist() if okay else None})
    result = observations(rows, path, 'OMNI_HRO_1MIN', 60, 'https://cdaweb.gsfc.nasa.gov/')
    result['metadata']['cdf_variables'] = original
    return result


def observations(rows, source, product, cadence, url):
    if not rows or any(b['utc_s'] <= a['utc_s'] for a, b in zip(rows, rows[1:])):
        raise ValueError('Empty, duplicate or nonmonotonic observation times')
    return {'schema': 'solar-wind-research/1', 'kind': 'observations', 'rows': rows,
            'metadata': {'title': product + ' · '+dt.datetime.fromtimestamp(rows[0]['utc_s'],dt.timezone.utc).strftime('%Y-%m-%d'), 'product': product, 'source_url': url,
                         'source_sha256': sha(source), 'source_revision': REV if cadence == 300 else pathlib.Path(source).name,
                         'coordinate': 'LOCAL_SUN_MINUS_X_NORTH_PLUS_Y', 'original_coordinate': 'Bx GSE (=GSM X), By/Bz GSM',
                         'rotation': '(-X_GSM,Z_GSM,Y_GSM)', 'units': 'SI', 'time_basis': 'bow_shock_nose_UTC',
                         'extra_delay_s': 0, 'cadence_s': cadence, 'interpolation': 'hold within one cadence; no gap filling',
                         'velocity': 'scalar magnitude only; no assumed transverse vector',
                         'limitations': '상류 입력 재생. 자기권 반응이나 미래 예측을 계산하지 않음. 원 관측/수신 시각은 이 보관본에 없음.'}}


def containing_bricks(lo,hi,queries):
    """Fast candidates, then a complete bounds scan for unresolved AMR points."""
    from scipy.spatial import cKDTree
    spans=hi-lo
    tree=cKDTree((lo+hi)*0.5)
    _,candidates=tree.query(queries,k=list(range(1,min(32,len(lo))+1)),workers=-1)
    containing=((queries[:,None,:]>=lo[candidates]-1e-8)&(queries[:,None,:]<=hi[candidates]+1e-8)).all(axis=2)
    volumes=np.prod(spans[candidates],axis=2)
    volumes[~containing]=np.inf
    chosen=candidates[np.arange(len(queries)),volumes.argmin(axis=1)]
    valid=np.isfinite(volumes.min(axis=1))
    # A coarse cell can contain a point whose nearest centers are all refined
    # neighbors. A full AABB scan guarantees coverage rather than fabricating gaps.
    for index in np.flatnonzero(~valid):
        q=queries[index]
        hits=np.flatnonzero(((q>=lo-1e-8)&(q<=hi+1e-8)).all(axis=1))
        if len(hits):
            chosen[index]=hits[np.prod(spans[hits],axis=1).argmin()]
            valid[index]=True
    return chosen,valid


def tecplot(path, shape=(65,41,21), bounds=((-24,40),(-20,20),(-10,10)), metadata=None):
    """Axis-aligned FEPOINT BRICK -> regular display volume.

    Locate containing original bricks and interpolate their 8 vertices. No nearest
    extrapolation outside covered cells; no divergence-preserving solver claim.
    """
    headers = []
    with pathlib.Path(path).open('rt', encoding='ascii') as f:
        while True:
            pos = f.tell()
            line = f.readline()
            if not line: raise ValueError('Tecplot contains no data')
            if re.match(r'^\s*[+-]?(\d|\.\d)', line):
                f.seek(pos)
                break
            headers.append(line.strip())
        header = '\n'.join(headers)
        if 'F=FEPOINT' not in header or 'ET=BRICK' not in header or 'COORDSYSTEM="GSM"' not in header:
            raise ValueError('Expected GSM FEPOINT BRICK data')
        expected = ['X [R]','Y [R]','Z [R]','`r [amu/cm^3]','U_x [km/s]','U_y [km/s]','U_z [km/s]',
                    'B_x [nT]','B_y [nT]','B_z [nT]','p [nPa]','J_x [`mA/m^2]','J_y [`mA/m^2]','J_z [`mA/m^2]']
        variables = re.findall(r'"([^"]+)"', next(h for h in headers if h.startswith('VARIABLES')))
        if variables != expected:raise ValueError('Unsupported Tecplot variable order/units; explicit adapter required')
        body_match = re.search(r'RBODY="([0-9.eE+-]+)"',header)
        if body_match is None:raise ValueError('Inner boundary radius must be supplied by source metadata')
        inner_radius = float(body_match.group(1))
        n = int(re.search(r',\s*N=\s*(\d+)', header).group(1))
        e = int(re.search(r',\s*E=\s*(\d+)', header).group(1))
        values = np.loadtxt(f, max_rows=n, dtype=np.float64)
        cells = np.atleast_2d(np.loadtxt(f, max_rows=e, dtype=np.int32))-1
    if values.shape != (n,14) or cells.shape != (e,8) or np.any(cells<0) or np.any(cells>=n):
        raise ValueError('Unsupported or malformed Tecplot variables/connectivity')
    points = rotation(values[:,:3])
    lo, hi = np.empty((e,3)), np.empty((e,3))
    for a in range(3):
        coordinates = points[cells,a]
        lo[:,a], hi[:,a] = coordinates.min(axis=1), coordinates.max(axis=1)
    spans = hi-lo
    if np.any(spans<=0): raise ValueError('Degenerate brick')
    # All vertices must be box corners. Reject curvilinear bricks rather than
    # applying an incorrect Cartesian interpolation to them.
    for a in range(3):
        relative = (points[cells,a]-lo[:,a,None])/spans[:,a,None]
        if not np.all((np.abs(relative)<1e-8)|(np.abs(relative-1)<1e-8)):
            raise ValueError('Curvilinear brick needs a different interpolator')
    axes_r = [np.linspace(*b,num=s) for b,s in zip(bounds,shape)]
    z,y,x = np.meshgrid(axes_r[2],axes_r[1],axes_r[0],indexing='ij')
    queries = np.column_stack([x.ravel(),y.ravel(),z.ravel()])
    chosen,valid = containing_bricks(lo,hi,queries)
    valid &= np.linalg.norm(queries,axis=1)>=inner_radius
    corners = points[cells[chosen]]
    rel = (queries-lo[chosen])/spans[chosen]
    corner_hi = np.abs((corners-lo[chosen,None,:])/spans[chosen,None,:]-1.0)<1e-8
    weights = np.prod(np.where(corner_hi,rel[:,None,:],1-rel[:,None,:]),axis=2)
    sampled = np.einsum('nv,nvf->nf',weights,values[cells[chosen],3:])
    valid &= np.isfinite(sampled).all(axis=1)&(sampled[:,0]>0)&(sampled[:,7]>=0)
    sampled[~valid]=0
    fields = {'n_m3': sampled[:,0]*AMU*1e6/MP, 'p_pa': sampled[:,7]*1e-9}
    for prefix, start, scale in [('u',1,1e3),('b',4,1e-9),('j',8,1e-6)]:
        vector = rotation(sampled[:,start:start+3])*scale
        for a,axis in enumerate('xyz'): fields[prefix+axis]=vector[:,a]
    # Display-grid diagnostic only, not the original AMR solver's CT residual.
    b = [fields['b'+a].reshape(shape[::-1]) for a in 'xyz']
    axes_m = [a*RE for a in axes_r]
    divergence = sum(np.gradient(b[i],axes_m[i],axis=2-i) for i in range(3))
    vm = valid.reshape(shape[::-1]).copy()
    for a in range(3): vm &= np.roll(valid.reshape(shape[::-1]),1,a)&np.roll(valid.reshape(shape[::-1]),-1,a)
    vm[[0,-1],:,:]=False;vm[:,[0,-1],:]=False;vm[:,:,[0,-1]]=False
    reference = np.maximum(np.sqrt(sum(v*v for v in b)),1e-30)
    diagnostic = float(np.median(np.abs(divergence[vm])*RE/reference[vm])) if vm.any() else None
    fields = {key: value.tolist() for key,value in fields.items()}
    result = {'schema':'solar-wind-research/1','kind':'mhd','axes_m':[a.tolist() for a in axes_m],
            'frames':[{'time_s':0.0,'valid':valid.tolist(),'fields':fields}],
            'metadata':{'title':'SWMF · 지자기 역전 765 ka 정상상태 사례','solver':'BATS-R-US 9.20',
                        'source_url':'https://doi.org/10.5281/zenodo.4628624','source_sha256':sha(path),
                        'source_revision':'Zenodo 4628624 v1, member 765.0', 'credit':'Gong et al. (2021/2022)',
                        'license':'CC-BY-4.0','coordinate':'LOCAL_SUN_MINUS_X_NORTH_PLUS_Y',
                        'original_coordinate':'GSM','rotation':'(-X_GSM,Z_GSM,Y_GSM)','units':'SI',
                        'time_basis':'steady_state','nominal_utc':'2001-03-21T03:00:00Z (file label, not observed event)',
                        'case_ka':765.0,'source_nodes':n,'source_cells':e,'inner_boundary_rp':inner_radius,'radius_m':RE,
                        'density_definition':'hydrogen-equivalent number from amu mass density / proton mass',
                        'current_definition':'Tecplot Greek-m (`m) denotes microampere; J converted with 1e-6',
                        'interpolation':'containing original Cartesian brick, trilinear vertices; display resampling only',
                        'display_grid_median_abs_divB_dx_over_B':diagnostic,
                        'limitations':'실제 공개 3D 정상상태 해석 결과. 현대 폭풍 사건/위성 차폐 검증 아님. 2 Rp 안쪽 제외. 표시 격자는 원 AMR보다 거침. 공간 보간은 div B를 보존하는 해석기가 아님.'}}
    if metadata is not None:
        required = ['title','solver','source_url','source_revision','time_basis','limitations','credit','license']
        if any(not isinstance(metadata.get(key),str) or not metadata[key] for key in required):
            raise ValueError('Custom MHD input requires its own source/solver/time/license metadata')
        if metadata['time_basis'] not in ['steady_state','UTC','simulation_seconds']:raise ValueError('Invalid time basis')
        result['metadata'].pop('case_ka')
        result['metadata'].pop('nominal_utc')
        for key in required:result['metadata'][key]=metadata[key]
        if metadata['time_basis']!='steady_state':
            stamp=metadata.get('time_s')
            if not isinstance(stamp,(int,float)) or not np.isfinite(stamp):raise ValueError('Physical time_s required')
            result['frames'][0]['time_s']=float(stamp)
    elif result['metadata']['source_sha256']!='dc608f9fe27ea3ad72f86f71077ee79a1209d14376bd52efcb7dd6a80e25a746':
        raise ValueError('Custom input needs --metadata; refusing incorrect Gong/765ka attribution')
    return result


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('mode',choices=['defaults','omni-cdf','mhd-tecplot'])
    p.add_argument('--input',type=pathlib.Path)
    p.add_argument('--output',type=pathlib.Path)
    p.add_argument('--metadata',type=pathlib.Path,help='Required source/solver/time/license JSON for custom MHD input')
    p.add_argument('--start',default='2015-03-17T00:00:00Z')
    p.add_argument('--stop',default='2015-03-17T12:00:00Z')
    args=p.parse_args()
    target=ROOT/'assets/research';raw=ROOT/'.runtime/research-raw'
    raw.mkdir(parents=True,exist_ok=True)
    if args.mode=='defaults':
        source=download(MIRROR+'PT/AMPS/data/T05/2015_OMNI_5m_with_TS05_variables.dat.gz',raw/'omni-2015-5m.dat.gz')
        save(omni_mirror(source,utc(args.start),utc(args.stop)),target/'omni-event.json')
        save(tecplot(fetch_mhd(raw)),target/'mhd-case.json')
    elif args.mode=='omni-cdf':
        save(omni_cdf(args.input,utc(args.start),utc(args.stop)),args.output or target/'omni-imported.json')
    else:
        meta=json.loads(args.metadata.read_text(encoding='utf-8')) if args.metadata else None
        save(tecplot(args.input,metadata=meta),args.output or target/'mhd-imported.json')


if __name__=='__main__': main()
