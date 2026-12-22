#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-atem-metadata.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory/ATEMMetadataFakeME.hpp" <<'PYFIXTURE'
from pathlib import Path
import re, sys
sdk = Path('Vendor/ATEM/BMDSwitcherAPI.h').read_text()
body = re.search(r'class BMD_PUBLIC IBMDSwitcherMixEffectBlock : public IUnknown\s*\{(.*?)\n\};', sdk, re.S).group(1)
lines = ['class MetadataFakeMixEffectBlock final : public IBMDSwitcherMixEffectBlock { public:',
         'HRESULT QueryInterface(REFIID, LPVOID *out) override { if (out) *out = nullptr; return E_NOINTERFACE; }',
         'ULONG AddRef() override { return ++refs; } ULONG Release() override { auto n = --refs; if (!n) delete this; return n; }']
for method, args in re.findall(r'virtual HRESULT (\w+) \((.*?)\) = 0;', body, re.S):
    args = re.sub(r'/\*.*?\*/', '', args, flags=re.S).strip()
    code = 'return E_NOTIMPL;'
    if method in ['GetProgramInput', 'GetPreviewInput']:
        parameter = re.findall(r'[A-Za-z_]\w*', args)[-1]
        code = '*' + parameter + (' = 1;' if method == 'GetProgramInput' else ' = 2;') + ' return S_OK;'
    lines.append('HRESULT ' + method + '(' + args + ') override { ' + code + ' }')
lines.append('private: std::atomic<ULONG> refs{1}; };')
Path(sys.argv[1]).write_text('\n'.join(lines))
PYFIXTURE
clang++ -std=c++17 -O2 -framework CoreFoundation -I "$test_directory" Scripts/atem-metadata-callback-regression.cpp -o "$test_directory/ATEMMetadataCallbacks"
"$test_directory/ATEMMetadataCallbacks"
