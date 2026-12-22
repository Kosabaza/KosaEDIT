#!/usr/bin/env python3
"""Capture/verify the exact sources and resources covered by the release gate."""
from pathlib import Path
import hashlib, json, sys, plistlib
ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / 'build/release-validation.json'
PUBLICATION_MANIFEST = 'docs/releases/0.12.1-documentation.json'

def publication_inputs(freeze):
    for section in ['sources', 'generators', 'images', 'publications']:
        for recorded, digest in freeze[section].items():
            path = Path(recorded)
            if path.is_absolute() or '..' in path.parts:
                raise SystemExit('Documentation paths must be relative to the repository: '+recorded)
            yield ROOT/path, digest

def inputs():
    files = []
    for name in ['Sources', 'Tests', 'Scripts', 'Assets', 'Vendor/ATEM', 'Vendor/DeckLink', 'Integrations/Companion/companion-module-kosaedit-control']:
        for p in (ROOT/name).rglob('*'):
            if p.is_file() and p.suffix != '.tgz' and not any(part in {'node_modules', '__pycache__', '.DS_Store', 'pkg'} for part in p.parts): files.append(p)
    files += [ROOT/'Package.swift']
    for kind in ['Manual', 'Companion', 'Changelog']:
        for language in ['PL', 'EN']: files.append(ROOT/f'output/pdf/KosaEdit-{kind}-{language}.pdf')
    files += [ROOT/'output/companion/companion-module-kosaedit-control-0.4.1.tgz',
        ROOT/'Vendor/FFmpeg/bin/ffmpeg', ROOT/'Vendor/FFmpeg/bin/ffprobe', ROOT/'Vendor/FFmpeg/bin/COPYING.LGPLv2.1',
        ROOT/'Vendor/FFmpeg/README.md', ROOT/'Vendor/FFmpeg/ffmpeg-9.0.2.tar.xz',
        ROOT/PUBLICATION_MANIFEST]
    freeze=json.loads((ROOT/PUBLICATION_MANIFEST).read_text())
    files.extend(path for path, _ in publication_inputs(freeze))
    return {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(set(files))}
def verify_publications():
    info=plistlib.loads((ROOT/'Scripts/Info.plist').read_bytes())
    freeze=json.loads((ROOT/PUBLICATION_MANIFEST).read_text())
    expected=info['CFBundleShortVersionString']+' ('+info['CFBundleVersion']+')'
    if freeze.get('version') != expected or not freeze.get('visual_review_complete'): raise SystemExit('Documentation version or visual review does not match the app')
    for actual, digest in publication_inputs(freeze):
        if not actual.is_file() or hashlib.sha256(actual.read_bytes()).hexdigest()!=digest: raise SystemExit('Documentation content changed after QA: '+str(actual))
mode = sys.argv[1]
verify_publications()
if mode == 'begin':
    Path(sys.argv[2]).write_text(json.dumps(inputs(), sort_keys=True))
elif mode == 'finish':
    before = json.loads(Path(sys.argv[2]).read_text())
    if before != inputs(): raise SystemExit('Sources changed during tests; rerun the release gate.')
    MANIFEST.parent.mkdir(exist_ok=True)
    MANIFEST.write_text(json.dumps({'formatVersion':1, 'validatedInputs': before, 'testLog': sys.argv[3]}, indent=2, sort_keys=True))
elif mode == 'verify':
    if not MANIFEST.exists() or json.loads(MANIFEST.read_text()).get('validatedInputs') != inputs():
        raise SystemExit('Release validation is missing or stale. Run Scripts/release-gate.sh.')
else: raise SystemExit('Use begin, finish or verify')
