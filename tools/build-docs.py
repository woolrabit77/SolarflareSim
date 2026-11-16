"""Minimal dependency-free Markdown -> HTML converter for the release documentation.

  python tools/build-docs.py <output_dir> [file.md ...]

Without file arguments it converts docs/manual.md and docs/file-formats.md. Supports headings,
paragraphs, nested bullet/numbered lists, pipe tables, fenced code, blockquotes, rules,
inline code, bold, italic, links and images. Links to *.md become *.html. Images are copied
next to the output (docs/images -> <output_dir>/images). Standard library only.
"""
import html, pathlib, re, shutil, sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
CSS = """
:root{color-scheme:light dark;--bg:#fff;--fg:#1d232b;--muted:#5b6672;--line:#d8dee6;--code:#f1f4f8;--accent:#1c6fa8}
@media (prefers-color-scheme:dark){:root{--bg:#10161d;--fg:#dde4ec;--muted:#98a4b1;--line:#2a3541;--code:#18212b;--accent:#6cb7e8}}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--fg);font:16px/1.7 "Noto Sans KR","Malgun Gothic","Segoe UI",system-ui,sans-serif}
.wrap{max-width:60rem;margin:0 auto;padding:1.5rem 1.25rem 4rem}
h1,h2,h3,h4{line-height:1.3;margin:2rem 0 .7rem}
h1{font-size:2rem;margin-top:.5rem}h2{font-size:1.5rem;border-bottom:1px solid var(--line);padding-bottom:.3rem}h3{font-size:1.2rem}
a{color:var(--accent)}
code{background:var(--code);padding:.1em .35em;border-radius:4px;font:.9em Consolas,"Cascadia Mono",monospace}
pre{background:var(--code);padding:.9rem 1rem;border-radius:8px;overflow:auto;border:1px solid var(--line)}
pre code{background:none;padding:0}
table{border-collapse:collapse;margin:1rem 0;display:block;overflow-x:auto;max-width:100%}
th,td{border:1px solid var(--line);padding:.4rem .7rem;text-align:left;vertical-align:top}
th{background:var(--code)}
blockquote{margin:1rem 0;padding:.2rem 1rem;border-left:4px solid var(--accent);color:var(--muted);background:var(--code)}
img{max-width:100%;height:auto}
hr{border:0;border-top:1px solid var(--line);margin:2rem 0}
nav.toc{border:1px solid var(--line);border-radius:8px;padding:.5rem 1rem;margin:1rem 0 2rem;background:var(--code)}
nav.toc ul{margin:.2rem 0;padding-left:1.2rem}nav.toc li{margin:.1rem 0}
footer{margin-top:3rem;color:var(--muted);font-size:.85rem}
@media print{:root{--bg:#fff;--fg:#000;--muted:#333;--line:#999;--code:#f2f2f2;--accent:#000}
body{font-size:11pt;line-height:1.5}.wrap{max-width:none;padding:0}
a{text-decoration:none}a[href^="http"]::after{content:" (" attr(href) ")";font-size:.8em}
h1,h2,h3,h4{break-after:avoid}pre,table,img,blockquote{break-inside:avoid}pre{white-space:pre-wrap;border:1px solid #999}
nav.toc{display:none}table{display:table}footer{display:none}}
"""


def slug(text):
    s = re.sub(r'<[^>]+>', '', text)
    s = re.sub(r'[^\w\- 가-힣]', '', s, flags=re.U).strip().lower().replace(' ', '-')
    return s or 'section'


def inline(text):
    codes = []

    def keep(m):
        codes.append('<code>%s</code>' % html.escape(m.group(1)))
        return '\x00%d\x00' % (len(codes) - 1)
    text = re.sub(r'`([^`]+)`', keep, text)
    text = html.escape(text, quote=False)
    text = re.sub(r'!\[([^\]]*)\]\(([^)\s]+)\)', lambda m: '<img src="%s" alt="%s">' % (m.group(2).replace('"', '%22'), html.escape(m.group(1))), text)

    def link(m):
        url = m.group(2)
        if not re.match(r'^[a-z]+://', url) and not url.startswith('#'):
            url = re.sub(r'\.md(#|$)', r'.html\1', url)
        return '<a href="%s">%s</a>' % (url.replace('"', '%22'), m.group(1))
    text = re.sub(r'\[([^\]]+)\]\(([^)\s]+)\)', link, text)
    text = re.sub(r'\*\*([^*]+)\*\*', r'<strong>\1</strong>', text)
    text = re.sub(r'(?<![\w*])\*([^*\s][^*]*)\*(?![\w*])', r'<em>\1</em>', text)
    text = re.sub(r'(?<![\w])_([^_\s][^_]*)_(?![\w])', r'<em>\1</em>', text)
    return re.sub(r'\x00(\d+)\x00', lambda m: codes[int(m.group(1))], text)


def split_row(line):
    line = line.strip()
    if line.startswith('|'): line = line[1:]
    if line.endswith('|') and not line.endswith('\\|'): line = line[:-1]
    return [c.strip().replace('\\|', '|') for c in re.split(r'(?<!\\)\|', line)]


LIST_RE = re.compile(r'^(\s*)([-*+]|\d+[.)])\s+(.*)$')


def convert(md):
    lines = md.replace('\r\n', '\n').replace('\r', '\n').split('\n')
    out, headings = [], []
    i, n = 0, len(lines)

    def para_end(k):
        return (k >= n or not lines[k].strip() or lines[k].startswith(('#', '```', '>', '|')) or LIST_RE.match(lines[k]) or re.match(r'^(-{3,}|\*{3,})\s*$', lines[k]))

    def render_list(start):
        # returns (html, next_index); nested by indentation
        k = start
        items = []  # (indent, ordered, text)
        while k < n:
            m = LIST_RE.match(lines[k])
            if m:
                items.append([len(m.group(1).replace('\t', '    ')), m.group(2)[0].isdigit(), m.group(3)])
                k += 1
            elif lines[k].strip() and lines[k].startswith((' ', '\t')) and items and not LIST_RE.match(lines[k]):
                items[-1][2] += ' ' + lines[k].strip(); k += 1
            else:
                break

        def build(pos, indent):
            parts = []
            ordered = items[pos][1]
            parts.append('<ol>' if ordered else '<ul>')
            while pos < len(items) and items[pos][0] >= indent:
                if items[pos][0] > indent:
                    sub, pos = build(pos, items[pos][0])
                    parts[-1] = parts[-1][:-5] + sub + '</li>' if parts[-1].endswith('</li>') else parts[-1]
                    continue
                parts.append('<li>%s</li>' % inline(items[pos][2]))
                pos += 1
            parts.append('</ol>' if ordered else '</ul>')
            return ''.join(parts), pos
        result, _ = build(0, items[0][0])
        return result, k

    while i < n:
        line = lines[i]
        if not line.strip():
            i += 1; continue
        if line.lstrip().startswith('<!--'):
            while i < n and '-->' not in lines[i]: i += 1
            i += 1; continue
        if line.startswith('```'):
            lang = line[3:].strip()
            i += 1; buf = []
            while i < n and not lines[i].startswith('```'):
                buf.append(lines[i]); i += 1
            i += 1
            out.append('<pre><code%s>%s</code></pre>' % (' class="language-%s"' % html.escape(lang) if lang else '', html.escape('\n'.join(buf))))
            continue
        m = re.match(r'^(#{1,4})\s+(.*?)\s*#*\s*$', line)
        if m:
            level = len(m.group(1)); text = inline(m.group(2)); hid = slug(m.group(2))
            if level in (2, 3): headings.append((level, hid, text))
            out.append('<h%d id="%s">%s</h%d>' % (level, hid, text, level)); i += 1; continue
        if re.match(r'^(-{3,}|\*{3,})\s*$', line):
            out.append('<hr>'); i += 1; continue
        if line.startswith('>'):
            buf = []
            while i < n and lines[i].startswith('>'):
                buf.append(lines[i][1:].lstrip()); i += 1
            out.append('<blockquote>%s</blockquote>' % convert('\n'.join(buf))[0]); continue
        if line.startswith('|') and i + 1 < n and re.match(r'^\|?\s*:?-{2,}', lines[i + 1]):
            head = split_row(line)
            aligns = [('center' if c.startswith(':') and c.endswith(':') else 'right' if c.endswith(':') else '') for c in split_row(lines[i + 1])]
            i += 2; rows = []
            while i < n and lines[i].startswith('|'):
                rows.append(split_row(lines[i])); i += 1

            def cell(tag, text, k):
                style = ' style="text-align:%s"' % aligns[k] if k < len(aligns) and aligns[k] else ''
                return '<%s%s>%s</%s>' % (tag, style, inline(text), tag)
            out.append('<table><thead><tr>%s</tr></thead><tbody>%s</tbody></table>' % (
                ''.join(cell('th', c, k) for k, c in enumerate(head)),
                ''.join('<tr>%s</tr>' % ''.join(cell('td', c, k) for k, c in enumerate(r)) for r in rows)))
            continue
        if LIST_RE.match(line):
            block, i = render_list(i); out.append(block); continue
        buf = [line.strip()]; i += 1
        while not para_end(i):
            buf.append(lines[i].strip()); i += 1
        out.append('<p>%s</p>' % inline(' '.join(buf)))
    return '\n'.join(out), headings


def page(title, body, headings, version):
    toc = ''
    if len(headings) > 3:
        items = ''.join('<li%s><a href="#%s">%s</a></li>' % (' style="margin-left:1rem"' if lv == 3 else '', hid, text) for lv, hid, text in headings)
        toc = '<nav class="toc"><strong>목차</strong><ul style="list-style:none;padding-left:0">%s</ul></nav>' % items
        body = body.replace('</h1>', '</h1>\n' + toc, 1)
    return ('<!doctype html>\n<html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">\n'
            '<title>%s</title><style>%s</style></head><body><div class="wrap">\n%s\n<footer>Solar Wind Lab %s</footer></div></body></html>\n') % (html.escape(title), CSS, body, html.escape(version))


def app_version():
    text = (ROOT / 'scripts/shield/app_info.gd').read_text(encoding='utf-8')
    m = re.search(r'^const VERSION := "([^"]+)"', text, re.M)
    return m.group(1) if m else ''


def main(argv):
    if not argv:
        raise SystemExit(__doc__)
    out_dir = pathlib.Path(argv[0]); out_dir.mkdir(parents=True, exist_ok=True)
    sources = [pathlib.Path(a) for a in argv[1:]] or [ROOT / 'docs/manual.md', ROOT / 'docs/file-formats.md']
    version = app_version()
    for src in sources:
        md = src.read_text(encoding='utf-8')
        body, headings = convert(md)
        m = re.search(r'^#\s+(.+)$', md, re.M)
        target = out_dir / (src.stem + '.html')
        target.write_text(page(m.group(1) if m else src.stem, body, headings, version), encoding='utf-8', newline='\n')
        print('wrote', target)
    images = ROOT / 'docs/images'
    if images.is_dir() and any(images.iterdir()):
        shutil.copytree(images, out_dir / 'images', dirs_exist_ok=True)


if __name__ == '__main__':
    main(sys.argv[1:])
