"""Lists the files inside a Godot 4 .pck or an exe with an embedded pck.
  python tools/list-pck.py build/SolarWindLab.exe [--check "assets/research/omni-event.json" ...]
Exit code 1 when a --check path is missing or a forbidden prefix (tests/, tools/, native/fixtures/) is present.
"""
import struct, sys

FORBIDDEN = ('tests/', 'tools/', 'native/fixtures/', 'docs/', '.scratch/', '.runtime/', 'exports/', 'build/', 'rust/')


def read_pack(path):
    with open(path, 'rb') as f:
        data = f.read()
    start = 0
    if data[:4] != b'GDPC':
        if data[-4:] != b'GDPC':
            raise SystemExit('no embedded PCK trailer found in ' + path)
        size = struct.unpack('<Q', data[-12:-4])[0]
        start = len(data) - 12 - size
        if data[start:start + 4] != b'GDPC':
            raise SystemExit('PCK header not found at expected offset')
    pos = start + 4
    pack_version, vmaj, vmin, vpatch, flags = struct.unpack_from('<IIIII', data, pos)
    pos += 20
    file_base, dir_offset = struct.unpack_from('<QQ', data, pos)
    pos += 16
    if pack_version < 3 or pack_version > 4:
        raise SystemExit('unsupported pack format version %d' % pack_version)
    entries = []
    pos = start + dir_offset
    count = struct.unpack_from('<I', data, pos)[0]
    pos += 4
    for _ in range(count):
        n = struct.unpack_from('<I', data, pos)[0]
        pos += 4
        name = data[pos:pos + n].split(b'\0')[0].decode('utf-8')
        pos += n
        offset, size = struct.unpack_from('<QQ', data, pos)
        pos += 16 + 16 + 4
        entries.append((name, size))
    return (pack_version, (vmaj, vmin, vpatch), flags), entries


def main(argv):
    if not argv:
        raise SystemExit(__doc__)
    path = argv[0]
    checks = argv[argv.index('--check') + 1:] if '--check' in argv else []
    info, entries = read_pack(path)
    names = [n.replace('res://', '') for n, _ in entries]
    print('pack format %d, engine %s, flags %d, %d files, %d bytes of content' % (info[0], '.'.join(map(str, info[1])), info[2], len(entries), sum(s for _, s in entries)))
    for n, s in sorted(entries):
        print('%10d  %s' % (s, n))
    bad = 0
    for item in checks:
        if not any(n == item for n in names):
            print('MISSING: ' + item); bad = 1
    for n in names:
        if n.startswith(FORBIDDEN):
            print('FORBIDDEN: ' + n); bad = 1
    sys.exit(bad)


if __name__ == '__main__':
    main(sys.argv[1:])
