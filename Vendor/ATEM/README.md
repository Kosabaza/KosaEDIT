# Blackmagic ATEM SDK header

`BMDSwitcherAPI.h` is the unmodified official Blackmagic Design SDK header installed with ATEM Switchers on this development Mac. Its redistribution license and copyright notice are retained at the top of the file.

Only the header is included. The proprietary runtime is **not** bundled. Install Blackmagic ATEM Switchers to provide `/Library/Application Support/Blackmagic Design/Switchers/BMDSwitcherAPI.bundle`. The bridge loads that bundle dynamically using the factory symbol specified by its matching official `BMDSwitcherAPIDispatch.cpp` (`GetBMDSwitcherDiscoveryInstance_0013`). Missing or incompatible runtime produces an actionable error, while the application can still run in rehearsal mode.

Official SDK downloads and documentation: https://www.blackmagicdesign.com/developer/products/atem/sdk-and-software
