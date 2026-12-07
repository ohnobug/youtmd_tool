"""Development-only renderer for the shipped, standalone illustrated guide."""
from pathlib import Path
import html
import re

root = Path(__file__).resolve().parents[1]
source = root / 'docs/V16使用说明.md'
destination = source.with_suffix('.html')
old = destination.read_text(encoding='utf-8')
head = old[:old.index('<body>')]
lines = source.read_text(encoding='utf-8').splitlines()


def inline(text):
    codes = []
    def code(match):
        codes.append('<code>' + html.escape(match[1]) + '</code>')
        return f'@@CODE{len(codes)-1}@@'
    text = re.sub(r'`([^`]+)`', code, text)
    text = html.escape(text)
    text = re.sub(r'\*\*(.+?)\*\*', r'<strong>\1</strong>', text)
    text = re.sub(r'\[([^\]]+)\]\(([^)]+)\)', r'<a href="\2">\1</a>', text)
    for index, value in enumerate(codes):
        text = text.replace(f'@@CODE{index}@@', value)
    return text


def special(text):
    return bool(re.match(r'^(#{1,3} |\d+\. |- |!\[|\|)', text))


blocks, toc = [], []
index, section = 0, 0
while index < len(lines):
    line = lines[index].strip()
    if not line:
        index += 1
        continue
    heading = re.match(r'^(#{1,3}) (.+)$', line)
    image = re.match(r'^!\[([^\]]*)\]\(([^)]+)\)$', line)
    if heading:
        level = len(heading[1])
        anchor = ''
        if level == 2:
            section += 1
            anchor = f' id="section-{section}"'
            toc.append(f'<li><a href="#section-{section}">{inline(heading[2])}</a></li>')
        blocks.append(f'<h{level}{anchor}>{inline(heading[2])}</h{level}>')
        index += 1
    elif image:
        alt, path = html.escape(image[1], quote=True), html.escape(image[2], quote=True)
        blocks.append(f'<figure><a href="{path}"><img src="{path}" alt="{alt}" loading="lazy" width="720"></a><figcaption>{alt} · 点击查看原图</figcaption></figure>')
        index += 1
    elif line.startswith('|'):
        rows = []
        while index < len(lines) and lines[index].strip().startswith('|'):
            cells = [cell.strip() for cell in lines[index].strip().strip('|').split('|')]
            if not all(re.fullmatch(r':?-+:?', cell) for cell in cells):
                rows.append(cells)
            index += 1
        table = '<div class="table-wrap"><table>'
        for row_index, cells in enumerate(rows):
            tag = 'th' if row_index == 0 else 'td'
            table += '<tr>' + ''.join(f'<{tag}>{inline(cell)}</{tag}>' for cell in cells) + '</tr>'
        blocks.append(table + '</table></div>')
    elif re.match(r'^(\d+\. |- )', line):
        ordered = bool(re.match(r'^\d+\.', line))
        tag = 'ol' if ordered else 'ul'
        pattern = r'^\d+\. (.+)$' if ordered else r'^- (.+)$'
        items = []
        while index < len(lines):
            item = re.match(pattern, lines[index].strip())
            if not item:
                break
            items.append('<li>' + inline(item[1]) + '</li>')
            index += 1
        blocks.append(f'<{tag}>' + ''.join(items) + f'</{tag}>')
    else:
        paragraph = [line]
        index += 1
        while index < len(lines) and lines[index].strip() and not special(lines[index].strip()):
            paragraph.append(lines[index].strip())
            index += 1
        blocks.append('<p>' + inline(' '.join(paragraph)) + '</p>')

body = ''.join(blocks)
navigation = '<nav aria-label="使用说明目录"><details open><summary>快速查找</summary><ol>' + ''.join(toc) + '</ol></details></nav>'
body = body.replace('<h2 id=', navigation + '<h2 id=', 1)
footer = '<footer class="footer">作者 ohnobug · <a href="https://github.com/ohnobug/youtmd_tool">https://github.com/ohnobug/youtmd_tool</a><br>官网 <a href="https://youtmd.com">https://youtmd.com</a> · 离线图文说明</footer>'
destination.write_text(head + '<body><main>' + body + footer + '</main></body></html>\n', encoding='utf-8')
print(f'Rendered {len(toc)} guide sections with local screenshots.')
