#!/usr/bin/env python3
"""Generate the English and Polish manuals from their Markdown sources."""
from pathlib import Path
import html
import re
import json
import hashlib
import argparse
import os
from PIL import Image as PILImage
from reportlab.lib import colors
from reportlab.lib.enums import TA_LEFT
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, PageBreak, Table, TableStyle, Flowable, KeepTogether, Image
from reportlab.platypus.tableofcontents import TableOfContents

ROOT = Path(__file__).resolve().parents[1]
VERSION = '0.12.1 (38)'
UPDATED = '2026-10-20'
DEFAULT_FONTS = Path.home() / '.cache/codex-runtimes/codex-primary-runtime/dependencies/native/libreoffice-headless/libreoffice/LibreOfficeDev.app/Contents/Resources/fonts/truetype'
FONTS = Path(os.environ.get('KOSA_DOC_FONTS', str(DEFAULT_FONTS))).expanduser()
for name, file in [('DejaVu', 'DejaVuSans.ttf'), ('DejaVu-Bold', 'DejaVuSans-Bold.ttf'), ('DejaVu-Mono', 'DejaVuSansMono.ttf')]:
    pdfmetrics.registerFont(TTFont(name, str(FONTS / file)))
pdfmetrics.registerFontFamily('DejaVu', normal='DejaVu', bold='DejaVu-Bold', italic='DejaVu', boldItalic='DejaVu-Bold')
NAVY = colors.HexColor('#152939')
ACCENT = colors.HexColor('#178BAB')
INK = colors.HexColor('#243746')
MUTED = colors.HexColor('#667883')
PALE = colors.HexColor('#F0F5F7')
BORDER = colors.HexColor('#D5E0E5')
PAGE_W, PAGE_H = A4
WIDTH = PAGE_W - 104
styles = {
    'cover': ParagraphStyle('cover', fontName='DejaVu-Bold', fontSize=40, leading=45, textColor=NAVY, spaceBefore=26, spaceAfter=18),
    'subtitle': ParagraphStyle('subtitle', fontName='DejaVu', fontSize=15, leading=21, textColor=INK, spaceAfter=12),
    'metadata': ParagraphStyle('metadata', fontName='DejaVu', fontSize=8.3, leading=12, textColor=MUTED, spaceAfter=21),
    'h2': ParagraphStyle('h2', fontName='DejaVu-Bold', fontSize=17, leading=23, textColor=NAVY, spaceBefore=0, spaceAfter=14, keepWithNext=True),
    'h3': ParagraphStyle('h3', fontName='DejaVu-Bold', fontSize=10.7, leading=15, textColor=ACCENT, spaceBefore=9, spaceAfter=5, keepWithNext=True),
    'body': ParagraphStyle('body', fontName='DejaVu', fontSize=9.5, leading=14.1, textColor=INK, spaceAfter=8),
    'bullet': ParagraphStyle('bullet', fontName='DejaVu', fontSize=9.3, leading=13.7, textColor=INK, leftIndent=12, firstLineIndent=-9, spaceAfter=5),
    'cell': ParagraphStyle('cell', fontName='DejaVu', fontSize=8.3, leading=12.1, textColor=INK),
    'headcell': ParagraphStyle('headcell', fontName='DejaVu-Bold', fontSize=8.3, leading=12.1, textColor=colors.white),
    'code': ParagraphStyle('code', fontName='DejaVu-Mono', fontSize=8, leading=12.3, textColor=NAVY, leftIndent=8, rightIndent=8, spaceAfter=2),
    'toc': ParagraphStyle('toc', fontName='DejaVu', fontSize=10.2, leading=16, textColor=NAVY, spaceBefore=5, spaceAfter=5, rightIndent=25),
    'caption': ParagraphStyle('caption', fontName='DejaVu', fontSize=8.4, leading=12.5, textColor=MUTED, spaceBefore=7, spaceAfter=13),
}

def inline(value):
    value = value.translate({ord(char): '-' for char in '\u2010\u2011\u2012\u2013\u2014\u2212'})
    value = html.escape(value)
    value = re.sub(r'\[([^\]]+)\]\((https?://[^)\s]+|#[^)\s]+)\)', r'<link href="\2" color="#178BAB">\1</link>', value)
    value = re.sub(r'\*\*(.*?)\*\*', r'<b>\1</b>', value)
    value = re.sub(r'`([^`]+)`', r'<font name="DejaVu-Mono" size="8.3">\1</font>', value)
    return value

class RouteDiagram(Flowable):
    def __init__(self):
        Flowable.__init__(self); self.width = WIDTH; self.height = 98
    def draw(self):
        c = self.canv
        c.setFillColor(PALE); c.roundRect(0, 0, self.width, self.height, 7, fill=1, stroke=0)
        for i, (label, blocks) in enumerate([
            ('PROGRAM', [(0, 0.31, '#52A9CF', 'CAM 1'), (0.32, 0.67, '#A083C5', 'CAM 2'), (0.68, 1, '#52A9CF', 'CAM 1')]),
            ('PREVIEW', [(0, 0.5, '#A083C5', 'CAM 2'), (0.51, 1, '#52A9CF', 'CAM 1')]),
            ('AUX 1', [(0, 1, '#52A9CF', 'CAM 1')])]):
            y = 68 - i * 25
            c.setFont('DejaVu-Bold', 7.2); c.setFillColor(MUTED); c.drawString(12, y+5, label)
            lane_x, lane_w = 95, self.width-110
            for start, end, color, text in blocks:
                c.setFillColor(colors.HexColor(color)); c.roundRect(lane_x + start * lane_w, y, (end-start) * lane_w, 18, 3, fill=1, stroke=0)
                c.setFillColor(colors.white); c.setFont('DejaVu-Bold', 7); c.drawString(lane_x+start*lane_w+7, y+6, text)
        c.setStrokeColor(ACCENT); c.setLineWidth(1.5); c.line(95+self.width*.34, 8, 95+self.width*.34, 92)

class BookDocument(SimpleDocTemplate):
    def afterFlowable(self, flowable):
        if isinstance(flowable, Paragraph) and hasattr(flowable, 'book_level'):
            title, key, level = flowable.getPlainText(), flowable.book_key, flowable.book_level
            self.canv.bookmarkPage(key)
            self.canv.addOutlineEntry(title, key, level=level, closed=level>0)
            if level==0: self.notify('TOCEntry', (0,title,self.page,key))

class Screenshot(Flowable):
    def __init__(self, path, maximum_height=630):
        super().__init__(); self.path=path
        with PILImage.open(path) as image: w,h=image.size
        scale=min(WIDTH/w,maximum_height/h); self.width,self.height=w*scale,h*scale
    def draw(self):
        x=(WIDTH-self.width)/2
        self.canv.drawImage(str(self.path),x,0,width=self.width,height=self.height,mask='auto')
        self.canv.setStrokeColor(BORDER); self.canv.setLineWidth(.6); self.canv.rect(x,0,self.width,self.height,fill=0,stroke=1)

class CoverArt(Flowable):
    def __init__(self): super().__init__(); self.width,self.height=WIDTH,225
    def draw(self):
        c=self.canv; c.setFillColor(NAVY); c.roundRect(0,0,WIDTH,220,12,fill=1,stroke=0)
        logo=ROOT/'Assets/AppIcon/KosaEdit-icon-3d.png'
        if logo.exists(): c.drawImage(str(logo),WIDTH-204,28,176,176,mask='auto',preserveAspectRatio=True)
        c.setFillColor(colors.white); c.setFont('DejaVu-Bold',18)
        for y,label in [(176,'PLAN'),(145,'REHEARSE'),(114,'DIRECT')]: c.drawString(24,y,label)
        c.setFillColor(colors.HexColor('#7CBBD0')); c.setFont('DejaVu',8.7)
        c.drawString(24,67,'TIMELINE / LTC / ATEM'); c.drawString(24,47,'Apple Silicon · macOS 14+')

class TeachingDiagram(Flowable):
    def __init__(self,kind,lang):
        super().__init__(); self.kind,self.lang=kind,lang; self.width=WIDTH
        self.height={'ripple':228,'referenceRipple':210,'shuttle':126,'clipboard':100,'selection':153,'recordedSources':157,'clock':133,'monitor':128,'ltcSongs':176,'songAudio':155,'fileRecording':190,'audioMatch':174,'descriptionWorkflow':158,'rolling':158,'networkAccess':156,'customShortcuts':170,'hiddenSelection':145,'batchMatch':180}.get(kind,120)
    def text(self,value,x,y,size=8,bold=False,color=INK):
        c=self.canv; c.setFillColor(color); c.setFont('DejaVu-Bold' if bold else 'DejaVu',size); c.drawString(x,y,value)
    def box(self,x,y,w,h,label,color=ACCENT):
        self.canv.setFillColor(color); self.canv.roundRect(x,y,w,h,4,fill=1,stroke=0)
        self.text(label,x+7,y+h/2-3,7.4,True,colors.white)
    def arrow(self,x1,y,x2):
        c=self.canv; c.setStrokeColor(MUTED); c.setLineWidth(1); c.line(x1,y,x2,y); c.line(x2-4,y+3,x2,y); c.line(x2-4,y-3,x2,y)
    def draw(self):
        c=self.canv; c.setFillColor(PALE); c.roundRect(0,0,WIDTH,self.height,7,fill=1,stroke=0); pl=self.lang=='PL'; orange=colors.HexColor('#A85F12')
        if self.kind=='customShortcuts':
            self.text('MAPA SKROTOW TIMELINE' if pl else 'TIMELINE KEYBOARD MAP',12,148,9,True)
            self.box(12,105,130,27,'KEY + MODIFIERS')
            self.arrow(146,118,171); self.box(176,105,130,27,'VALIDATE / SPRAWDZ')
            self.arrow(310,118,335); self.box(340,105,130,27,'SAVE / ZAPISZ',colors.HexColor('#4C6C63'))
            self.box(12,56,210,26,'CONFLICT / RESERVED',colors.HexColor('#A85F12'))
            self.text('Inna kombinacja' if pl else 'Choose another combination',232,65,8)
            self.text('Default: jedna akcja. Reset: cala mapa. Import / Export: preferencje.' if pl else 'Default: one action. Reset: whole map. Import / Export: preferences.',12,28,8)
            self.text('Fokus timeline; pola tekstowe zachowuja zwykle pisanie.' if pl else 'Timeline focus required; text fields keep native typing.',12,13,7.8)
        elif self.kind=='hiddenSelection':
            self.text('ZAZNACZENIE A WIDOK' if pl else 'SELECTION AND DISPLAY SCOPE',12,122,9,True)
            self.box(12,77,458,28,'4 SELECTED / 2 HIDDEN / 2 SONGS',colors.HexColor('#4C6C63'))
            self.box(12,34,210,26,'SHOW SELECTED')
            self.arrow(227,47,250)
            self.box(258,34,212,26,'VIEW ONLY / NO SEEK',colors.HexColor('#9A6EA6'))
            self.text('Remove hidden: zmienia wybor, nie usuwa ujec.' if pl else 'Remove hidden: changes selection, never deletes shots.',12,13,7.8)
        elif self.kind=='batchMatch':
            self.text('JEDEN KONCERT, WIELE UTWOROW' if pl else 'ONE CONCERT, SEVERAL SONGS',12,158,9,True)
            for x,label in [(12,'CONCERT AUDIO x1'),(176,'SONG REFERENCES'),(340,'CANDIDATES')]: self.box(x,111,130,27,label)
            self.arrow(146,124,171); self.arrow(310,124,335)
            for x,label in [(12,'PREVIEW EACH'),(176,'REVIEWED GROUP'),(340,'1 UNDO / APPLY')]: self.box(x,58,130,27,label,colors.HexColor('#9A6EA6'))
            self.arrow(146,71,171); self.arrow(310,71,335)
            self.text('Wyniki wymagaja sprawdzenia. TC, ujecia i audio utworu bez zmian.' if pl else 'Review every result. Song TC, shots and listening audio stay unchanged.',12,28,8)
            self.text('Zmiana projektu lub pliku uniewaznia stary wynik.' if pl else 'A changed project or file invalidates old results.',12,13,7.8)
        elif self.kind=='descriptionWorkflow':
            self.text('SZYBKIE OPISYWANIE UJEC' if pl else 'FAST SHOT DESCRIPTION WORKFLOW',12,136,9,True)
            for x,label in [(12,'KAMERA / CAM'),(176,'PALETA / SEARCH'),(340,'ENTER: APPLY')]: self.box(x,89,130,27,label)
            self.arrow(146,102,171); self.arrow(310,102,335)
            self.box(12,42,130,27,'KOLEJKA / QUEUE',colors.HexColor('#9A6EA6'))
            self.arrow(146,55,171)
            self.box(176,42,130,27,'APPLY AND NEXT',colors.HexColor('#9A6EA6'))
            self.arrow(310,55,335)
            self.box(340,42,130,27,'1 UNDO / APPLY',colors.HexColor('#4C6C63'))
            self.text('Queue / Sequential: nawigacja przesuwa TC; sam zapis tekstu nie.' if pl else 'Queue / Sequential: navigation seeks; saving text alone does not.',12,16,7.8)
        elif self.kind=='audioMatch':
            self.text('POROWNAJ TO SAMO WYKONANIE' if pl else 'COMPARE THE SAME PERFORMANCE',12,153,9,True)
            self.box(12,107,125,26,'AUDIO: 4-90 s',colors.HexColor('#9A6EA6'))
            self.text('+',144,115,12,True,MUTED)
            self.box(160,107,125,26,'VIDEO: <=6 h',colors.HexColor('#4C6C63'))
            self.arrow(292,120,332)
            self.box(339,107,139,26,'ANALIZA' if pl else 'ANALYSE')
            self.text('SPRAWDZ WYNIK, POTEM ZATWIERDZ' if pl else 'REVIEW THE RESULT, THEN APPLY',12,83,8,True)
            self.box(12,39,140,26,'PROPOZYCJE' if pl else 'CANDIDATES')
            self.arrow(158,52,173)
            self.box(180,39,140,26,'PREVIEW: MUTE',colors.HexColor('#A85F12'))
            self.arrow(326,52,341)
            self.box(348,39,130,26,'APPLY',colors.HexColor('#4C6C63'))
            self.text('Bez zmiany audio, ujec i TC utworu.' if pl else 'Audio, shots and song TC stay unchanged.',12,16,8)
        elif self.kind=='ltcSongs':
            self.text('UTWOR: DWA OSOBNE ZRODLA' if pl else 'SONG: TWO SEPARATE SOURCES',12,154,9,True)
            self.box(12,109,119,29,'LTC WAV',colors.HexColor('#4C6C63'))
            self.arrow(136,123,157)
            self.box(162,109,151,29,'ODCZYT / DECODE')
            self.arrow(318,123,339)
            self.box(344,109,134,29,'TC + NAZWA' if pl else 'TC + NAME')
            self.text('Kod + pozycja probki -> poczatek TC; bez odtwarzania LTC.' if pl else 'Code + sample position -> start TC; no LTC playback.',12,88,7.8)
            self.box(12,41,119,29,'AUDIO / MUSIC',colors.HexColor('#9A6EA6'))
            self.arrow(136,55,157)
            self.box(162,41,151,29,'PLIK UTWORU' if pl else 'SONG FILE')
            self.arrow(318,55,339)
            self.box(344,41,134,29,'ODSLUCH' if pl else 'LISTENING')
            self.text('Zakres pliku + TC ustalaja odsluch; wyciszenie i wyjscie osobno.' if pl else 'Source range + timeline TC determine listening; mute/output separately.',12,18,7.8)
        elif self.kind=='songAudio':
            self.text('JEDEN ODSLUCH AUDIO + OBRAZ' if pl else 'ONE AUDIO SOURCE + PICTURE',12,133,9,True)
            self.box(12,88,151,27,'VIDEO: PICTURE',colors.HexColor('#4C6C63'))
            self.arrow(168,101,236)
            self.box(241,88,237,27,'VIDEO PREVIEW')
            self.box(12,41,151,27,'SONG / VIDEO AUDIO',colors.HexColor('#9A6EA6'))
            self.arrow(168,54,186)
            self.box(191,41,145,27,'SOURCE + MUTE')
            self.arrow(341,54,359)
            self.box(364,41,114,27,'AUDIO OUTPUT')
            self.text('Automatic: audio utworu, a przy braku - audio wideo.' if pl else 'Automatic: song audio when assigned, otherwise video audio.',12,18,7.8)
        elif self.kind=='ripple':
            for title_y,y1,y2,key,label in [(208,169,137,'Q','poprzednia granica -> wskaznik' if pl else 'previous edit -> playhead'),(102,65,33,'W','wskaznik -> nastepna granica' if pl else 'playhead -> next edit')]:
                self.text(key+': '+label,12,title_y,9,True)
                self.text('PRZED' if pl else 'BEFORE',12,y1+7,7,True,MUTED); self.text('PO' if pl else 'AFTER',12,y2+7,7,True,MUTED)
                self.box(90,y1,100,22,'CAM 1'); self.box(190,y1,164,22,'CAM 2',colors.HexColor('#9A6EA6'))
                if key=='Q': self.box(90,y2,100,22,'CAM 1'); self.box(190,y2,112,22,'CAM 2',colors.HexColor('#9A6EA6'))
                else: self.box(90,y2,48,22,'CAM 1'); self.box(138,y2,164,22,'CAM 2',colors.HexColor('#9A6EA6'))
                removed_x=190 if key=='Q' else 138
                c.setFillColor(orange); c.rect(removed_x,y1,52,22,fill=1,stroke=0); self.text(key,removed_x+17,y1+7,8,True,colors.white)
                x=242 if key=='Q' else 138; c.setStrokeColor(orange); c.line(x,y1-6,x,y1+31)
        elif self.kind=='referenceRipple':
            self.text('Q: ujecia zmieniaja czas, wideo pozostaje stale' if pl else 'Q: cue timing changes, reference video stays fixed',12,188,9,True)
            x0,step=101,10.4
            for second in [0,10,20,30]: self.text(str(second)+'s',x0+second*step-5,167,7,color=MUTED)
            for y,label in [(132,'PRZED: CUE' if pl else 'BEFORE: CUE'),(102,'PRZED: VIDEO' if pl else 'BEFORE: VIDEO'),(62,'PO: CUE' if pl else 'AFTER: CUE'),(32,'PO: VIDEO' if pl else 'AFTER: VIDEO')]:
                self.text(label,12,y+7,6.7,True,MUTED)
                c.setFillColor(colors.HexColor('#E3ECEF')); c.roundRect(x0,y,30*step,22,3,fill=1,stroke=0)
            for y,durations in [(132,[10,10,10]),(62,[10,8,10])]:
                x=x0
                for index,duration in enumerate(durations): self.box(x,y,duration*step,22,'' if y==132 and index==1 else 'CAM '+str(index+1),ACCENT if index!=1 else colors.HexColor('#9A6EA6')); x+=duration*step
            for y in [102,32]: self.box(x0,y,30*step,22,'REFERENCE VIDEO · In / Out / TC',colors.HexColor('#4C6C63'))
            c.setFillColor(orange); c.rect(x0+10*step,132,2*step,22,fill=1,stroke=0)
            self.text('CAM 2',x0+12*step+7,140,7.4,True,colors.white)
            c.setStrokeColor(orange); c.line(x0+12*step,126,x0+12*step,160); self.text('Q',x0+12*step+3,155,7,True,orange)
            self.text('Długość utworu i czas medium bez zmian.' if pl else 'Song duration and media timing remain unchanged.',12,12,7.8)
        elif self.kind=='shuttle':
            self.text('J <  K = pauza  > L' if pl else 'J <  K = pause  > L',12,104,10,True)
            for index,label in enumerate(['1x','1.25x','1.5x','2x','3x','4x','6x','8x']): self.box(12+index*58,61,50,24,label)
            self.text('Ten sam klawisz: szybciej. Przeciwny: jeden stopien wolniej.' if pl else 'Same key: accelerate. Opposite key: slow down one step.',12,36,8)
            self.text('Przy 1x przeciwny klawisz zmienia kierunek.' if pl else 'At 1x the opposite key changes direction.',12,18,8)
        elif self.kind=='recordedSources':
            self.text('ZRODLO + GOTOWY ODCINEK' if pl else 'SOURCE + COMPLETED TAKE',12,136,9,True)
            self.box(12,91,124,28,'SDK: SuperSource',colors.HexColor('#4C6C63'))
            self.arrow(141,105,169)
            self.box(174,91,151,28,'REC: PGM / PVW / AUX')
            self.arrow(330,105,352)
            self.box(357,91,121,28,'UTWOR' if pl else 'SONG')
            self.box(12,34,183,28,'CAM 41 -> input ID',colors.HexColor('#9A6EA6'))
            self.arrow(200,48,242)
            self.box(247,34,231,28,'UJECIE + KAMERA / 1 UNDO' if pl else 'CUE + CAMERA / 1 UNDO')
            self.text('Po przelaczeniu lub Stop REC; tylko dostepne wejscia SDK.' if pl else 'On source change or Stop REC; only reported SDK inputs.',12,14,7.7)
        elif self.kind=='selection':
            self.text('ZAZNACZANIE UJEC' if pl else 'SELECT SHOTS',12,131,9,True)
            for y,label in [(88,'CAM 1'),(57,'CAM 2')]:
                self.text(label,12,y+7,7,True,MUTED)
                c.setFillColor(colors.HexColor('#DCE7EC')); c.roundRect(75,y,258,23,3,fill=1,stroke=0)
            self.box(88,88,90,23,'A');self.box(190,88,92,23,'B')
            self.box(112,57,90,23,'C',colors.HexColor('#9A6EA6'));self.box(242,57,77,23,'D',colors.HexColor('#9A6EA6'))
            c.setStrokeColor(ACCENT);c.setLineWidth(1.7);c.setDash(4,2);c.rect(80,52,133,65,fill=0,stroke=1);c.setDash()
            self.text('Shift + klik' if pl else 'Shift + click',350,100,8,True)
            self.text('+ / -',375,79,10,True,ACCENT)
            self.text('Delete',350,55,9,True)
            self.text('Cmd+Z: Undo',350,36,8)
            self.text('Puste miejsce -> prostokat. Zmiany tekstu z menu dotycza jednego ujecia.' if pl else 'Empty lane -> marquee. Context-menu text paste affects one shot.',12,15,7.5)
        elif self.kind=='clipboard':
            for x,label in [(12,'Cmd+C'),(176,'Wskaznik' if pl else 'Playhead'),(340,'Cmd+V')]: self.box(x,44,130,30,label)
            self.arrow(146,59,171); self.arrow(310,59,335)
            self.text('Kamera + wyjscie + parametry; nowy identyfikator, nowy czas.' if pl else 'Camera + output + parameters; new identifier, new time.',12,21,8)
        elif self.kind=='rolling':
            self.text('ROLLING: OPTION + PRZECIAGNIJ KRAWEDZ' if pl else 'ROLLING: OPTION + DRAG SHARED EDGE',12,136,9,True)
            self.text('PRZED' if pl else 'BEFORE',12,106,7,True,MUTED)
            self.text('PO' if pl else 'AFTER',12,67,7,True,MUTED)
            for y,boundary in [(97,230),(58,280)]:
                self.box(88,y,boundary-88,25,'CAM 1')
                self.box(boundary,y,390-boundary,25,'CAM 2',colors.HexColor('#9A6EA6'))
                c.setStrokeColor(orange); c.setLineWidth(2); c.line(boundary,y-3,boundary,y+30)
            self.text('Option + strzalki: 1f / z Shift: 5f' if pl else 'Option + arrows: 1f / with Shift: 5f',12,34,8,True)
            self.text('Skrajne granice i dalsze czasy pozostaja bez zmian.' if pl else 'Outer boundaries and later cue timing stay fixed.',12,15,8)
        elif self.kind=='networkAccess':
            self.text('ROLE SIECIOWE' if pl else 'NETWORK ROLES',12,135,9,True)
            for y,left,right,tint in [(95,'OPERATOR / CAM 2','PODGLAD CAM 2' if pl else 'CAM 2 MONITOR',ACCENT),(59,'DIRECTOR','PODGLAD WSZYSTKICH' if pl else 'ALL-CAMERA MONITOR',colors.HexColor('#4C6C63')),(23,'COMPANION','CONTROL + FEEDBACK',colors.HexColor('#9A6EA6'))]:
                self.box(12,y,165,26,left,tint); self.arrow(183,y+13,220); self.box(227,y,251,26,right,tint)
        elif self.kind=='clock':
            for y,labels in [(79,['LTC INPUT','MONITOR / FOLLOW','SHOW CLOCK']),(23,['INTERNAL CLOCK','TIMELINE / ARM','M/E + AUX'])]:
                self.box(12,y,124,30,labels[0]); self.arrow(141,y+15,171); self.box(176,y,138,30,labels[1]); self.arrow(319,y+15,341); self.box(346,y,132,30,labels[2])
            c.setStrokeColor(MUTED); c.line(412,75,412,63); c.line(412,63,245,63); c.line(245,63,245,56)
            self.text('Monitor odczytuje. Follow prowadzi zegar. ARM steruje wyjsciami.' if pl else 'Monitor reads. Follow drives the clock. ARM controls outputs.',12,119,7.8)
        elif self.kind=='fileRecording':
            self.text('ODDZIELNE START / STOP' if pl else 'INDEPENDENT START / STOP',12,168,10,True)
            for y,left,middle,right,tint in [
                (121,'LTC INPUT','MONITOR: PCM','LTC WAV',ACCENT),
                (80,'AUDIO INPUT','SHOW CLOCK TC','WAV / BWF',colors.HexColor('#9A6EA6')),
                (39,'M/E + AUX','SWITCHER REC','TIMELINE CUES',colors.HexColor('#4C6C63'))]:
                self.box(12,y,123,28,left,tint); self.arrow(140,y+14,169)
                self.box(174,y,151,28,middle,tint); self.arrow(330,y+14,352)
                self.box(357,y,121,28,right,tint)
            self.text('TC pierwszej probki + zdarzenia zegara w pliku JSON.' if pl else 'First-sample timecode + clock events in a JSON sidecar.',12,15,7.8)
        elif self.kind=='monitor':
            self.box(12,51,153,32,'PROJECT: MONITOR VIEWS')
            for y,label in [(88,'OPERATOR'),(51,'TABLET'),(14,'DIRECTOR')]: self.box(266,y,212,29,label); self.arrow(169,y+14,262)
            self.text('Kolejnosc / widocznosc / pola / zakres' if pl else 'Order / visibility / fields / scope',12,20,7.8)


def make_table(lines):
    rows = []
    for line in lines:
        cells = [cell.strip() for cell in line.strip().strip('|').split('|')]
        if all(re.fullmatch(r':?-+:?', cell) for cell in cells):
            continue
        rows.append(cells)
    values = [[Paragraph(inline(cell), styles['headcell' if i==0 else 'cell']) for cell in row] for i,row in enumerate(rows)]
    if len(values[0]) == 2:
        col_widths = [WIDTH*.34, WIDTH*.66]
    else:
        col_widths = [WIDTH / len(values[0])] * len(values[0])
    table = Table(values, colWidths=col_widths, repeatRows=1, hAlign='LEFT')
    table.setStyle(TableStyle([
        ('BACKGROUND', (0,0), (-1,0), NAVY),
        ('ROWBACKGROUNDS', (0,1), (-1,-1), [colors.white, PALE]),
        ('VALIGN', (0,0), (-1,-1), 'TOP'),
        ('LEFTPADDING', (0,0), (-1,-1), 9), ('RIGHTPADDING',(0,0),(-1,-1),9),
        ('TOPPADDING',(0,0),(-1,-1),6), ('BOTTOMPADDING',(0,0),(-1,-1),6),
        ('LINEBELOW',(0,-1),(-1,-1),.5,BORDER),
    ]))
    return table


def parse(source,lang,allow_missing_images=False):
    lines = source.splitlines(); story=[]; idx=0; chapter=0; figure=0
    while idx < len(lines):
        line=lines[idx].strip()
        if not line: idx+=1; continue
        if line=='[page]': story.append(PageBreak()); idx+=1; continue
        if line=='[toc]':
            story.append(Paragraph('Spis treści' if lang=='PL' else 'Contents',styles['h2']))
            toc=TableOfContents(); toc.levelStyles=[styles['toc']]; toc.dotsMinLevel=0
            story.extend([toc,PageBreak()]); idx+=1; continue
        if line.startswith('# '):
            story.append(Paragraph(inline(line[2:]),styles['cover']))
            story.append(Paragraph(inline(lines[idx+1]),styles['subtitle']))
            story.append(Paragraph(inline(lines[idx+2]),styles['metadata']))
            story.append(CoverArt()); story.append(Spacer(1,20)); idx+=3; continue
        if line.startswith('## '):
            if story and not isinstance(story[-1],PageBreak): story.append(PageBreak())
            chapter+=1; para=Paragraph(inline(line[3:]),styles['h2']); para.book_level=0; para.book_key=f'chapter-{chapter}'; story.append(para); idx+=1; continue
        if line.startswith('### '):
            para=Paragraph(inline(line[4:]),styles['h3']); para.book_level=1; para.book_key='section-'+hashlib.sha256((str(idx)+line).encode()).hexdigest()[:16]; story.append(para); idx+=1; continue
        directive=re.fullmatch(r'\[(image|diagram|note|warning):(.*)\]',line)
        if directive:
            kind,payload=directive.groups(); parts=payload.split('|',2); name,caption=parts[0],parts[1] if len(parts)>1 else ''
            if kind in ['image','diagram']:
                figure+=1
                if kind=='image':
                    path=ROOT/name
                    if not path.exists():
                        if allow_missing_images: idx+=1; continue
                        raise FileNotFoundError(path)
                    drawing=Screenshot(path,maximum_height=float(parts[2]) if len(parts)>2 else 630)
                else: drawing=RouteDiagram() if name=='routes' else TeachingDiagram(name,lang)
                label=('Rys. ' if lang=='PL' else 'Figure ')+str(figure)+'. '
                story.append(KeepTogether([drawing,Paragraph('<b>'+inline(label)+'</b>'+inline(caption),styles['caption'])])); idx+=1; continue
            body=Paragraph('<b>'+inline(name)+'</b><br/>'+inline(caption),styles['body']); box=Table([[body]],colWidths=[WIDTH])
            box.setStyle(TableStyle([('BACKGROUND',(0,0),(-1,-1),PALE),('LINEBEFORE',(0,0),(-1,-1),3,colors.HexColor('#A85F12') if kind=='warning' else ACCENT),('LEFTPADDING',(0,0),(-1,-1),12),('RIGHTPADDING',(0,0),(-1,-1),12),('TOPPADDING',(0,0),(-1,-1),10),('BOTTOMPADDING',(0,0),(-1,-1),6)]))
            story.extend([box,Spacer(1,10)]); idx+=1; continue
        if line.startswith('|'):
            group=[]
            while idx<len(lines) and lines[idx].strip().startswith('|'): group.append(lines[idx]); idx+=1
            story.append(make_table(group)); story.append(Spacer(1,9)); continue
        if line.startswith('```'):
            idx+=1; code=[]
            while idx<len(lines) and not lines[idx].strip().startswith('```'):
                code.append(Paragraph(html.escape(lines[idx]).replace(' ','&#160;'),styles['code'])); idx+=1
            box=Table([[code]],colWidths=[WIDTH]); box.setStyle(TableStyle([('BACKGROUND',(0,0),(-1,-1),PALE),('BOX',(0,0),(-1,-1),.6,BORDER),('TOPPADDING',(0,0),(-1,-1),8),('BOTTOMPADDING',(0,0),(-1,-1),8)]))
            story.extend([box,Spacer(1,10)]); idx+=1; continue
        if line.startswith('- '): story.append(Paragraph('• '+inline(line[2:]),styles['bullet'])); idx+=1; continue
        if re.match(r'^\d+\. ',line): story.append(Paragraph(inline(line),styles['bullet'])); idx+=1; continue
        group=[line]; idx+=1
        while idx<len(lines) and lines[idx].strip() and not lines[idx].strip().startswith(('#','|','- ','```','[')) and not re.match(r'^\d+\. ',lines[idx].strip()): group.append(lines[idx].strip()); idx+=1
        story.append(Paragraph(inline(' '.join(group)),styles['body']))
    return story


def decorate(canvas, doc, lang, kind):
    canvas.saveState()
    canvas.setFillColor(NAVY); canvas.rect(0,PAGE_H-12,PAGE_W,12,fill=1,stroke=0)
    canvas.setFont('DejaVu-Bold',8); canvas.setFillColor(NAVY); canvas.drawString(52,PAGE_H-36,'KosaEdit')
    canvas.setFont('DejaVu',7.5); canvas.setFillColor(MUTED)
    header = ('PODRĘCZNIK / DOKUMENTACJA' if lang=='PL' else 'USER MANUAL / DOCUMENTATION') if kind=='Manual' else ('COMPANION / INTEGRACJA' if lang=='PL' else 'COMPANION / INTEGRATION')
    canvas.drawRightString(PAGE_W-52,PAGE_H-36,header)
    canvas.setStrokeColor(BORDER); canvas.setLineWidth(.5); canvas.line(52,39,PAGE_W-52,39)
    canvas.setFont('DejaVu',7.2); canvas.drawString(52,25,VERSION+'  |  '+UPDATED+'  |  '+lang)
    canvas.drawRightString(PAGE_W-52,25,str(doc.page))
    canvas.restoreState()


def main():
    parser=argparse.ArgumentParser(); parser.add_argument('--allow-missing-images',action='store_true'); parser.add_argument('--kind',action='append',choices=['Manual','Companion'],help='Build only the selected publication kind; may be repeated.'); args=parser.parse_args()
    out=ROOT/'output/pdf'; out.mkdir(parents=True,exist_ok=True)
    manifest=[]
    for kind, stem in [('Manual', 'manual'), ('Companion', 'companion')]:
      if args.kind and kind not in args.kind: continue
      for lang in ['PL','EN']:
        source=(ROOT/f'docs/{stem}-{lang.lower()}.md').read_text()
        target=out/f'KosaEdit-{kind}-{lang}.pdf'
        title='KosaEdit - '+(('Podręcznik użytkownika' if lang=='PL' else 'User manual') if kind=='Manual' else ('Integracja Companion' if lang=='PL' else 'Companion integration'))
        subject = f'Development version {VERSION}: ' + ('complete user manual, timeline keyboard workflows and project configuration' if kind=='Manual' else 'Companion integration guide; module 0.4.1; LAN API 0.7 / Feedback 1')
        doc=BookDocument(str(target),pagesize=A4,leftMargin=52,rightMargin=52,topMargin=60,bottomMargin=52,title=title,author='KosaEdit',subject=subject)
        doc.multiBuild(parse(source,lang,args.allow_missing_images),onFirstPage=lambda c,d,l=lang,k=kind:decorate(c,d,l,k),onLaterPages=lambda c,d,l=lang,k=kind:decorate(c,d,l,k))
        manifest.append({'path':str(target),'pages':doc.page,'sha256':hashlib.sha256(target.read_bytes()).hexdigest()})
        print(str(target)+f': {doc.page} pages')
    qa=ROOT/'tmp/pdfs'; qa.mkdir(parents=True,exist_ok=True); (qa/'manual-manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2))
if __name__=='__main__': main()
