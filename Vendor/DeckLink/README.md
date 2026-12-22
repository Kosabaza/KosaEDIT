# Blackmagic DeckLink headers

These are the unmodified, permissively licensed Blackmagic Design headers mirrored in the pinned OBS Studio `30.1.2` release at `plugins/decklink/mac/decklink-sdk`. The Blackmagic copyright and full redistribution license are retained in each header. No OBS implementation code or proprietary runtime is included.

Source: https://github.com/obsproject/obs-studio/tree/30.1.2/plugins/decklink/mac/decklink-sdk

The bridge uses the compatible COM interfaces in these headers with the installed Blackmagic Desktop Video runtime. It dynamically loads `/Library/Frameworks/DeckLinkAPI.framework` or the older `/Library/Application Support/Blackmagic Design/Blackmagic DeckLink/DeckLinkAPI.bundle`, using the matching official dispatch factory symbols `CreateDeckLinkIteratorInstance_0004` and `CreateVideoConversionInstance_0001`.

Capture is a preview path: SDK pixel conversion produces 8-bit BGRA. It is not an HDR reference monitor, a recorder or a calibrated color pipeline. Device input mode and format support are checked through the SDK, and automatic mode detection is enabled only when advertised by the device.

Official documentation: https://sdk-doc.blackmagicdesign.com/decklink-sdk/
