"""Keeps the documentation tables in step with the code.

  python tools/check-docs.py                      check: generated blocks equal what the code says (exit 1 + list otherwise)
  python tools/check-docs.py --godot <godot.exe>  also re-dump the recorder channels with Godot and compare with
                                                   docs/generated/channels.json (catches a stale JSON)
  python tools/check-docs.py --update --godot <godot.exe>
                                                   regenerate docs/generated/channels.json and rewrite every block

Generated blocks sit between `<!-- BEGIN:name -->` and `<!-- END:name -->` in docs/manual.md and
docs/file-formats.md. Never edit inside them: change the code and run --update.
Sources: docs/generated/channels.json (from tools/dump_channels.gd = Recorder.CHANNELS),
scripts/shield/shield_lab.gd (shortcut registry, SECTIONS), scripts/model/config.gd (settings keys).
"""
import json, pathlib, re, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
JSON_PATH = ROOT / 'docs/generated/channels.json'
FILES = {'manual': ROOT / 'docs/manual.md', 'formats': ROOT / 'docs/file-formats.md'}
KIND = {'state': '순간값', 'cumulative': '누적', 'interval': '구간'}
ROLE = {'': '', 'smoothed': '이동평균', 'uncertainty': '상대 오차'}


def esc(text):
    return str(text).replace('|', '\\|').replace('\n', ' ')


def unit(u):
    return '개수' if u == '1' else u


# ---------------------------------------------------------------- renderers

def channel_table(d):
    base = [c for c in d['channels'] if c['role'] != 'smoothed']
    out = []
    order = []
    for c in d['channels']:
        if c['group'] not in order:
            order.append(c['group'])
    for group in order:
        text = d['groups'].get(group, group)
        rows = [c for c in base if c['group'] == group]
        if not rows:
            continue
        out.append('#### %s' % text)
        out.append('')
        out.append('| 키 | 이름 | 단위 | 종류 | 설명 |')
        out.append('| --- | --- | --- | --- | --- |')
        for c in rows:
            out.append('| `%s` | %s | %s | %s | %s |' % (c['key'], esc(c['label']), esc(unit(c['unit'])), KIND[c['kind']] + (' (오차)' if c['role'] == 'uncertainty' else ''), esc(c['desc'])))
        out.append('')
    smoothed = [c['key'] for c in d['channels'] if c['role'] == 'smoothed']
    out.append('#### 이동평균 변형 (%d개)' % len(smoothed))
    out.append('')
    out.append('모든 구간 채널과 근접 영역 밀도 비에는 `<키>_ma` 이동평균 변형이 있습니다. 최근 W개 표본의 평균이며 W는 기록 설정의 “이동평균 창”입니다. 단위와 의미는 원래 채널과 같습니다.')
    out.append('')
    out.append('`' + '`, `'.join(smoothed) + '`')
    return '\n'.join(out).rstrip('\n')


def all_keys(d):
    keys = ['time_s', 'elapsed_s', 'shield_on'] + [c['key'] for c in d['channels']]
    lines, line = [], ''
    for k in keys:
        piece = k + ', '
        if len(line) + len(piece) > 96:
            lines.append(line.rstrip())
            line = ''
        line += piece
    lines.append(line.rstrip().rstrip(','))
    return '```\n%s\n```\n\n보조 열 3개 + 측정 채널 %d개 = **%d개 열**입니다.' % ('\n'.join(lines), len(d['channels']), len(keys))


def csv_header(d):
    cols = ['time_s [s]', 'elapsed_s [s]', 'shield_on [1]'] + ['%s [%s]' % (c['key'], c['unit']) for c in d['channels']]
    return '```\n%s\n```' % ','.join(cols)


def constants(d):
    zones = ', '.join('%g' % z for z in d['zones_rp'])
    defaults = ', '.join('`%s`' % k for k in d['default_channels'])
    return '\n'.join([
        '- 기록 형식: `schema` = `"%s"`, `version` = %d, `minor` = %d' % (d['schema'], d['version'], d['minor']),
        '- 반복 실행 형식: `schema` = `"%s"` (`version`, `minor`은 같음)' % d['ensemble_schema'],
        '- 한 기록의 표본은 최대 **%s개**, 비교에 한 번에 불러오는 기록은 최대 **%d개**입니다.' % (format(d['max_rows'], ','), d['max_loaded']),
        '- 이동평균 창 기본값 %d표본(1~%d), 근접 영역 A·B·C 반경 기본값 %s Rp' % (d['smooth_window'], d['max_smooth_window'], zones),
        '- 그래프의 기본 채널: %s' % defaults,
    ])


def shortcuts():
    src = (ROOT / 'scripts/shield/shield_lab.gd').read_text(encoding='utf-8')
    sections = re.search(r'const SECTIONS := \[(.*?)\]', src).group(1)
    names = re.findall(r'"([^"]+)"', sections)
    rows, none = [], []
    for m in re.finditer(r'\bc\.add\("([a-z0-9_]+)", "([^"]*)", "([^"]*)"', src):
        cid, label, key = m.groups()
        if key:
            rows.append((key.replace('|', ' 또는 '), label))
        else:
            none.append(label)
    rows.append(('Ctrl+1 ~ Ctrl+%d' % len(names), '항목 선택: ' + ' · '.join(names)))
    out = ['| 단축키 | 동작 |', '| --- | --- |'] + ['| `%s` | %s |' % (esc(k), esc(l)) for k, l in rows]
    out += ['', '단축키가 없는 명령(**메뉴** 버튼 또는 해당 화면의 버튼으로 실행): ' + ', '.join(none) + '.']
    return '\n'.join(out)


def blocks(d):
    return {'channel-table': ('manual', channel_table(d)), 'shortcuts': ('manual', shortcuts()), 'constants-manual': ('manual', constants(d)),
            'channel-keys': ('formats', all_keys(d)), 'csv-header': ('formats', csv_header(d)), 'constants-formats': ('formats', constants(d))}


# ---------------------------------------------------------------- block plumbing

def pattern(name):
    return re.compile(r'<!-- BEGIN:%s -->\n(.*?)\n?<!-- END:%s -->' % (re.escape(name), re.escape(name)), re.S)


def dump_channels(godot, target):
    cmd = [str(godot), '--headless', '--path', str(ROOT), '--script', 'res://tools/dump_channels.gd', '--', str(target)]
    r = subprocess.run(cmd, capture_output=True, text=True, encoding='utf-8', errors='replace')
    if r.returncode != 0 or not pathlib.Path(target).exists():
        raise SystemExit('Godot dump failed (%d):\n%s%s' % (r.returncode, r.stdout, r.stderr))


def load():
    return json.loads(JSON_PATH.read_text(encoding='utf-8'))


def main(argv):
    update = '--update' in argv
    godot = argv[argv.index('--godot') + 1] if '--godot' in argv else None
    problems = []
    if update:
        if not godot:
            raise SystemExit('--update needs --godot <path>')
        JSON_PATH.parent.mkdir(parents=True, exist_ok=True)
        dump_channels(godot, JSON_PATH)
        raw = JSON_PATH.read_text(encoding='utf-8').replace('\r\n', '\n')
        JSON_PATH.write_text(raw, encoding='utf-8', newline='\n')
    elif godot:
        with tempfile.TemporaryDirectory() as tmp:
            fresh = pathlib.Path(tmp) / 'channels.json'
            dump_channels(godot, fresh)
            if json.loads(fresh.read_text(encoding='utf-8')) != load():
                problems.append('docs/generated/channels.json is stale (Recorder.CHANNELS changed): run  python tools/check-docs.py --update --godot <godot>')
    if not JSON_PATH.exists():
        raise SystemExit('docs/generated/channels.json is missing: run with --update --godot <godot>')
    d = load()
    texts = {k: p.read_text(encoding='utf-8').replace('\r\n', '\n') for k, p in FILES.items()}
    for name, (file_key, body) in blocks(d).items():
        m = pattern(name).search(texts[file_key])
        if not m:
            problems.append('%s: block "%s" is missing (<!-- BEGIN:%s --> ... <!-- END:%s -->)' % (FILES[file_key].name, name, name, name))
        elif update:
            block = '<!-- BEGIN:%s -->' % name + chr(10) + body + chr(10) + '<!-- END:%s -->' % name
            texts[file_key] = texts[file_key][:m.start()] + block + texts[file_key][m.end():]
        elif m.group(1).rstrip(chr(10)) != body:
            problems.append('%s: block "%s" differs from the code' % (FILES[file_key].name, name))
    if update:
        for k, p in FILES.items():
            p.write_text(texts[k], encoding='utf-8', newline='\n')
        print('updated docs/generated/channels.json and %d blocks (%d channels)' % (len(blocks(d)), len(d['channels'])))
        problems = [p for p in problems if 'is missing' in p]

    # every settings key must be described in the file format spec
    config = (ROOT / 'scripts/model/config.gd').read_text(encoding='utf-8')
    defaults = re.search(r'static func defaults\(\) -> Dictionary:(.*?)\n\treturn c', config, re.S)
    for key in re.findall(r'"([a-z0-9_]+)":', defaults.group(1)) if defaults else []:
        if '`%s`' % key not in texts['formats']:
            problems.append('file-formats.md: settings key `%s` is not described' % key)

    if problems:
        print('docs are out of date:')
        for p in problems:
            print('  - ' + p)
        sys.exit(1)
    print('docs match the code: %d channels, %d generated blocks' % (len(d['channels']), len(blocks(d))))


if __name__ == '__main__':
    main(sys.argv[1:])
