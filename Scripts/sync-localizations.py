#!/usr/bin/env python3
"""Keep Cocoa and SwiftUI localization resources identical to the UI catalog."""
from pathlib import Path
import json, sys
root = Path(__file__).resolve().parents[1] / 'Sources/KosaEdit/Resources'
catalogs = {lang: json.loads((root/(lang+'.json')).read_text()) for lang in ['en', 'pl']}
if set(catalogs['en']) != set(catalogs['pl']): raise SystemExit('English and Polish localization keys differ')
for language, catalog in catalogs.items():
    destination = root / (language+'.lproj') / 'Localizable.strings'
    text = '\n'.join(json.dumps(k, ensure_ascii=False) + ' = ' + json.dumps(v, ensure_ascii=False) + ';' for k,v in sorted(catalog.items())) + '\n'
    if '--check' in sys.argv:
        if not destination.exists() or destination.read_text() != text: raise SystemExit('Localization resources are stale: '+str(destination))
    else:
        destination.parent.mkdir(exist_ok=True); destination.write_text(text)
print('Localization catalogs match: '+str(len(catalogs['en']))+' keys per language')
