#!/usr/bin/env python3
"""Build the Polish and English release changelogs from editable Markdown."""
from pathlib import Path
import html
import re
import os
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, PageBreak, Table, TableStyle

ROOT = Path(__file__).resolve().parents[1]
VERSION = '0.12.1 (38)'
DATE = '2026-10-20'
DEFAULT_FONTS = Path.home() / '.cache/codex-runtimes/codex-primary-runtime/dependencies/native/libreoffice-headless/libreoffice/LibreOfficeDev.app/Contents/Resources/fonts/truetype'
FONTS = Path(os.environ.get('KOSA_DOC_FONTS', str(DEFAULT_FONTS))).expanduser()
for name, filename in [('ChangeSans', 'DejaVuSans.ttf'), ('ChangeBold', 'DejaVuSans-Bold.ttf')]:
    pdfmetrics.registerFont(TTFont(name, str(FONTS / filename)))
pdfmetrics.registerFontFamily('ChangeSans', normal='ChangeSans', bold='ChangeBold', italic='ChangeSans', boldItalic='ChangeBold')
NAVY = colors.HexColor('#152939')
ACCENT = colors.HexColor('#178BAB')
INK = colors.HexColor('#243746')
MUTED = colors.HexColor('#667883')
PALE = colors.HexColor('#F0F5F7')
BORDER = colors.HexColor('#D5E0E5')
PAGE_W, PAGE_H = A4
WIDTH = PAGE_W - 104
STYLES = {
    'title': ParagraphStyle('change-title', fontName='ChangeBold', fontSize=27, leading=34, textColor=NAVY, spaceAfter=9),
    'subtitle': ParagraphStyle('change-subtitle', fontName='ChangeSans', fontSize=12, leading=18, textColor=INK, spaceAfter=7),
    'meta': ParagraphStyle('change-meta', fontName='ChangeSans', fontSize=8, leading=12, textColor=MUTED, spaceAfter=16),
    'h2': ParagraphStyle('change-h2', fontName='ChangeBold', fontSize=16, leading=21, textColor=NAVY, spaceAfter=10, keepWithNext=True),
    'h3': ParagraphStyle('change-h3', fontName='ChangeBold', fontSize=10.5, leading=15, textColor=ACCENT, spaceBefore=8, spaceAfter=5, keepWithNext=True),
    'body': ParagraphStyle('change-body', fontName='ChangeSans', fontSize=9.3, leading=13.9, textColor=INK, spaceAfter=7),
    'bullet': ParagraphStyle('change-bullet', fontName='ChangeSans', fontSize=9.3, leading=13.9, textColor=INK, leftIndent=10, firstLineIndent=-10, spaceAfter=5),
    'cell': ParagraphStyle('change-cell', fontName='ChangeSans', fontSize=8.4, leading=12.4, textColor=INK),
    'headcell': ParagraphStyle('change-headcell', fontName='ChangeBold', fontSize=8.4, leading=12.4, textColor=colors.white),
}

def inline(value):
    value = value.translate({ord(c): '-' for c in '\u2010\u2011\u2012\u2013\u2014\u2212'})
    value = html.escape(value)
    value = re.sub(r'\*\*(.*?)\*\*', r'<b>\1</b>', value)
    value = re.sub(r'`([^`]+)`', r'<b>\1</b>', value)
    return value

def comparison(lines):
    rows = []
    for line in lines:
        cells = [c.strip() for c in line.strip('|').split('|')]
        if all(re.fullmatch(r':?-+:?', c) for c in cells):
            continue
        rows.append(cells)
    values = [[Paragraph(inline(c), STYLES['headcell' if i == 0 else 'cell']) for c in row] for i, row in enumerate(rows)]
    widths = [WIDTH*.19, WIDTH*.37, WIDTH*.44] if len(rows[0]) == 3 else [WIDTH/len(rows[0])]*len(rows[0])
    table = Table(values, colWidths=widths, repeatRows=1, hAlign='LEFT')
    table.setStyle(TableStyle([
        ('BACKGROUND', (0,0), (-1,0), NAVY),
        ('ROWBACKGROUNDS', (0,1), (-1,-1), [PALE, colors.white]),
        ('VALIGN', (0,0), (-1,-1), 'TOP'),
        ('LEFTPADDING', (0,0), (-1,-1), 8), ('RIGHTPADDING', (0,0), (-1,-1), 8),
        ('TOPPADDING', (0,0), (-1,-1), 7), ('BOTTOMPADDING', (0,0), (-1,-1), 7),
        ('LINEBELOW', (0,-1), (-1,-1), .5, BORDER),
    ]))
    return table

def parse(source):
    lines = source.splitlines()
    story = []
    index = 0
    while index < len(lines):
        line = lines[index].strip()
        if not line:
            index += 1; continue
        if line == '[page]':
            story.append(PageBreak()); index += 1; continue
        if line.startswith('# '):
            story.extend([Paragraph(inline(line[2:]), STYLES['title']),
                          Paragraph(inline(lines[index+1]), STYLES['subtitle']),
                          Paragraph(inline(lines[index+2]), STYLES['meta'])])
            index += 3; continue
        if line.startswith('## '):
            story.append(Paragraph(inline(line[3:]), STYLES['h2'])); index += 1; continue
        if line.startswith('### '):
            story.append(Paragraph(inline(line[4:]), STYLES['h3'])); index += 1; continue
        if line.startswith('|'):
            group = []
            while index < len(lines) and lines[index].strip().startswith('|'):
                group.append(lines[index].strip()); index += 1
            story.extend([comparison(group), Spacer(1, 9)]); continue
        if line.startswith('- '):
            story.append(Paragraph('• '+inline(line[2:]), STYLES['bullet'])); index += 1; continue
        group = [line]; index += 1
        while index < len(lines) and lines[index].strip() and not lines[index].strip().startswith(('#','|','- ','[page]')):
            group.append(lines[index].strip()); index += 1
        story.append(Paragraph(inline(' '.join(group)), STYLES['body']))
    return story

def decorate(canvas, doc, lang):
    canvas.saveState()
    canvas.setFillColor(NAVY); canvas.rect(0, PAGE_H-12, PAGE_W, 12, fill=1, stroke=0)
    canvas.setFont('ChangeBold', 8); canvas.drawString(52, PAGE_H-36, 'KosaEdit')
    canvas.setFont('ChangeSans', 7.5); canvas.setFillColor(MUTED)
    canvas.drawRightString(PAGE_W-52, PAGE_H-36, 'DZIENNIK ZMIAN' if lang == 'PL' else 'CHANGELOG')
    canvas.setStrokeColor(BORDER); canvas.setLineWidth(.5); canvas.line(52, 39, PAGE_W-52, 39)
    canvas.setFont('ChangeSans', 7.2); canvas.drawString(52, 25, VERSION+'  |  '+DATE+'  |  '+lang)
    canvas.drawRightString(PAGE_W-52, 25, str(doc.page))
    canvas.restoreState()

def main():
    output = ROOT/'output/pdf'
    output.mkdir(parents=True, exist_ok=True)
    for lang in ['PL','EN']:
        source = (ROOT/f'docs/changelog-{lang.lower()}.md').read_text()
        destination = output/f'KosaEdit-Changelog-{lang}.pdf'
        title = 'KosaEdit - '+('Dziennik zmian' if lang == 'PL' else 'Changelog')
        doc = SimpleDocTemplate(str(destination), pagesize=A4, leftMargin=52, rightMargin=52,
            topMargin=61, bottomMargin=52, title=title, author='KosaEdit',
            subject=VERSION+' vs 0.12.0 (37), including previous releases through 0.8.2 (15)')
        doc.build(parse(source), onFirstPage=lambda c,d,l=lang:decorate(c,d,l),
                  onLaterPages=lambda c,d,l=lang:decorate(c,d,l))
        print(destination)

if __name__ == '__main__':
    main()
