# FFmpeg media tools

KosaEdit 0.3 includes FFmpeg and ffprobe 9.0.2 compiled for Apple Silicon from the official, unmodified FFmpeg release source. They inspect MXF metadata and create local ProRes playback proxies. Original media remains linked and unchanged. Network protocols are disabled in this build.

Official source: https://ffmpeg.org/releases/ffmpeg-9.0.2.tar.xz

Source archive SHA-256: `8c3850283eb25fa026482078a04051e0be17347b09ef81a0849bec15a96e002e`.

The source archive and extracted source are retained in `Vendor/FFmpeg/`. The exact reproducible configuration is in `Scripts/build-media-tools.sh`. `ffbuild/config.log` and `ffbuild/config.mak` inside the source directory retain this build's compiler checks and enabled features. No FFmpeg source modifications were made.

License: LGPL version 2.1 or later. A copy is supplied alongside the executables at `Contents/Resources/MediaTools/COPYING.LGPLv2.1`. FFmpeg runs as a separate executable; KosaEdit does not link against its libraries. A separately configured FFmpeg executable may be selected in the reference inspector. Before distributing the app, provide recipients with this notice, license and corresponding FFmpeg source archive/build instructions.

Enabled media: MXF and QuickTime/MOV demuxing; H.264, HEVC, MPEG-2, ProRes, AAC and selected PCM decoders; ProRes Proxy and PCM encoders; MOV muxing and required scaling/audio filters. This build does not include every format supported by a full FFmpeg installation.
