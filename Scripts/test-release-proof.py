#!/usr/bin/env python3
"""Negative checks use a private fixture; production artifacts are never edited."""
from pathlib import Path
import hashlib, json, plistlib, tempfile
root = Path(__file__).resolve().parents[1]
namespace={'__file__':str(root/'Scripts/release-gate.py')}
exec((root/'Scripts/release-gate.py').read_text().split('mode = sys.argv[1]')[0], namespace)
with tempfile.TemporaryDirectory(prefix='kosa-release-proof-') as temporary:
    fixture=Path(temporary); namespace['ROOT']=fixture
    def write(name, data):
        path=fixture/name;path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(data);return path
    write('Package.swift',b'fixture')
    source=write('Sources/Example.swift',b'stable source')
    info={'CFBundleShortVersionString':'0.12.1','CFBundleVersion':'38'}
    write('Scripts/Info.plist',plistlib.dumps(info))
    publications={}
    for kind in ['Manual','Companion','Changelog']:
        for language in ['PL','EN']:
            path=write(f'output/pdf/KosaEdit-{kind}-{language}.pdf',b'verified PDF fixture')
            publications[str(path.relative_to(fixture))]=hashlib.sha256(path.read_bytes()).hexdigest()
    for name in ['output/companion/companion-module-kosaedit-control-0.4.1.tgz',
        'Vendor/FFmpeg/bin/ffmpeg','Vendor/FFmpeg/bin/ffprobe','Vendor/FFmpeg/bin/COPYING.LGPLv2.1',
        'Vendor/FFmpeg/README.md','Vendor/FFmpeg/ffmpeg-9.0.2.tar.xz']:
        write(name,b'required artifact fixture')
    manual=write('docs/manual-en.md',b'verified manual source')
    freeze={'version':'0.12.1 (38)','visual_review_complete':True,'publications':publications,
            'sources':{str(manual.relative_to(fixture)):hashlib.sha256(manual.read_bytes()).hexdigest()}, 'generators':{}, 'images':{}}
    freeze_file=write(namespace['PUBLICATION_MANIFEST'],json.dumps(freeze).encode())
    namespace['verify_publications'](); before=namespace['inputs']();print('PASS matching reviewed publication version and resources accepted')
    pdf=fixture/next(iter(publications)); pdf.write_bytes(b'replaced')
    try: namespace['verify_publications'](); raise AssertionError('Modified PDF accepted')
    except SystemExit: print('PASS replaced PDF rejected')
    pdf.write_bytes(b'verified PDF fixture'); manual.write_bytes(b'edited after QA')
    try: namespace['verify_publications'](); raise AssertionError('Stale manual accepted')
    except SystemExit: print('PASS changed documentation source rejected')
    manual.write_bytes(b'verified manual source'); source.write_bytes(b'changed during build')
    assert namespace['inputs']()!=before;print('PASS source mutation changes validation fingerprint')
    source.write_bytes(b'stable source'); tools=fixture/'Vendor/FFmpeg/bin/ffmpeg';tools.write_bytes(b'replaced tool')
    assert namespace['inputs']()!=before;print('PASS replacement media tool changes validation fingerprint')
    tools.write_bytes(b'required artifact fixture'); freeze['visual_review_complete']=False;freeze_file.write_text(json.dumps(freeze))
    try: namespace['verify_publications'](); raise AssertionError('Unreviewed docs accepted')
    except SystemExit: print('PASS missing visual review rejected')
    freeze['visual_review_complete']=True;freeze['version']='0.10.1 (34)';freeze_file.write_text(json.dumps(freeze))
    try: namespace['verify_publications'](); raise AssertionError('Stale docs version accepted')
    except SystemExit: print('PASS wrong documentation version rejected')
print('Release proof regression: 7 passed, 0 failed')
