#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-atem-bridge.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
python3 - "$test_directory/ATEMFakeInterfaces.hpp" <<'PY'
from pathlib import Path
import re,sys
sdk=Path('Vendor/ATEM/BMDSwitcherAPI.h').read_text()
# Mechanical default stubs implement unused SDK slots; the behavioral overrides
# below exercise the actual production snapshot/dispatch code with counters.
classes={'IBMDSwitcher':'FakeSwitcher','IBMDSwitcherInput':'FakeInput','IBMDSwitcherMixEffectBlock':'FakeMixEffectBlock','IBMDSwitcherInputAux':'FakeInputAux','IBMDSwitcherMacroPool':'FakeMacroPool','IBMDSwitcherMacroControl':'FakeMacroControl'}
lines=[]
for interface,name in classes.items():
 body=re.search(r'class BMD_PUBLIC '+interface+r' : public IUnknown\s*\{(.*?)\n\};',sdk,re.S).group(1)
 methods=re.findall(r'virtual HRESULT (\w+) \((.*?)\) = 0;',body,re.S)
 lines.append('class '+name+' final : public '+interface+' { public:')
 if interface=='IBMDSwitcherInput':lines.append('explicit FakeInput(BMDSwitcherInputId id):id(id){} BMDSwitcherInputId id;')
 lines += ['HRESULT QueryInterface(REFIID,LPVOID*out)override{if(out)*out=nullptr;return E_NOINTERFACE;}','ULONG AddRef()override{return ++refs;} ULONG Release()override{auto n=--refs;if(!n)delete this;return n;}']
 for method,args in methods:
  args=re.sub(r'/\*.*?\*/','',args,flags=re.S).strip()
  parameters=[] if args=='void' or not args else [re.findall(r'[A-Za-z_]\w*',a)[-1] for a in args.split(',')]
  first=parameters[0] if parameters else ''
  code='return E_NOTIMPL;'
  overrides={
   ('IBMDSwitcher','GetProductName'):f'*{first}=static_cast<CFStringRef>(CFRetain(CFSTR("Private ATEM")));return S_OK;',
   ('IBMDSwitcher','GetVideoMode'):f'++calls.videoMode;*{first}=bmdSwitcherVideoMode1080p25;return S_OK;',
   ('IBMDSwitcherInput','GetPortType'):f'*{first}=id>=8000?bmdSwitcherPortTypeAuxOutput:bmdSwitcherPortTypeExternal;return S_OK;',
   ('IBMDSwitcherInput','GetInputAvailability'):f'++calls.availability;*{first}=fakeAvailability;return S_OK;',
   ('IBMDSwitcherInput','GetInputId'):f'++calls.inputIDs;*{first}=id;return S_OK;',
   ('IBMDSwitcherInput','GetLongName'):f'++calls.names;metadataReadGate();*{first}=CFStringCreateWithCString(kCFAllocatorDefault,fakeName.c_str(),kCFStringEncodingUTF8);return S_OK;',
   ('IBMDSwitcherInput','GetShortName'):f'++calls.names;*{first}=static_cast<CFStringRef>(CFRetain(CFSTR("CAM")));return S_OK;',
   ('IBMDSwitcherMixEffectBlock','GetProgramInput'):f'++calls.program;*{first}=fakeProgram;return S_OK;',
   ('IBMDSwitcherMixEffectBlock','GetPreviewInput'):f'++calls.preview;*{first}=fakePreview;return S_OK;',
   ('IBMDSwitcherMixEffectBlock','GetInTransition'):f'++calls.transition;*{first}=fakeTransition;return S_OK;',
   ('IBMDSwitcherMixEffectBlock','GetInputAvailabilityMask'):f'*{first}=static_cast<BMDSwitcherInputAvailability>(~uint32_t(0));return S_OK;',
   ('IBMDSwitcherMixEffectBlock','SetProgramInput'):f'++calls.dispatches;fakeProgram={first};return S_OK;',
   ('IBMDSwitcherInputAux','GetInputSource'):f'*{first}=3;return S_OK;',
   ('IBMDSwitcherInputAux','GetInputAvailabilityMask'):f'*{first}=static_cast<BMDSwitcherInputAvailability>(~uint32_t(0));return S_OK;',
   ('IBMDSwitcherMacroPool','GetMaxCount'):f'++calls.macros;*{first}=100;return S_OK;',
  }
  if interface=='IBMDSwitcherMacroPool':
   if method in ['IsValid','HasUnsupportedOps']:code=f'++calls.macros;*{parameters[-1]}='+('true' if method=='IsValid' else 'false')+';return S_OK;'
   if method=='GetName':code=f'++calls.macros;*{parameters[-1]}=static_cast<CFStringRef>(CFRetain(CFSTR("Private macro")));return S_OK;'
  code=overrides.get((interface,method),code)
  lines.append('HRESULT '+method+'('+args+')override{'+code+'}')
 lines.append('private:std::atomic<ULONG>refs{1};};')
Path(sys.argv[1]).write_text('\n'.join(lines))
PY
clang++ -std=c++17 -O2 -framework CoreFoundation -I "$test_directory" Scripts/atem-bridge-poll-regression.cpp -o "$test_directory/ATEMBridgePoll"
"$test_directory/ATEMBridgePoll"
