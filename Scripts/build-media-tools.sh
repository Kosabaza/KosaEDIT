#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"

# Official LGPL source archive, retained alongside the build configuration.
media_source="$PWD/Vendor/FFmpeg/ffmpeg-9.0.2"
media_output="$PWD/Vendor/FFmpeg/bin"
if [[ ! -f "$media_source/configure" ]]; then
  print -u2 'Download the official FFmpeg 9.0.2 source archive into Vendor/FFmpeg and extract it first.'
  exit 1
fi
cd "$media_source"
./configure --prefix="$media_output" --disable-doc --disable-debug --disable-network \
  --disable-autodetect --disable-everything --disable-x86asm \
  --extra-cflags=-mmacosx-version-min=14.0 --extra-ldflags=-mmacosx-version-min=14.0 \
  --enable-ffmpeg --enable-ffprobe --enable-pthreads \
  --enable-demuxer=mxf,mov --enable-muxer=mov \
  --enable-decoder=h264,hevc,mpeg2video,prores,pcm_s16le,pcm_s16be,pcm_s24le,pcm_s24be,pcm_s32le,aac \
  --enable-parser=h264,hevc,mpegvideo,aac \
  --enable-encoder=prores_ks,pcm_s16le \
  --enable-protocol=file \
  --enable-filter=scale,format,aresample,null,anull,buffer,buffersink,abuffer,abuffersink
make -j6
mkdir -p "$media_output"
cp ffmpeg ffprobe "$media_output/"
cp COPYING.LGPLv2.1 "$media_output/"
print 'Media tools ready in Vendor/FFmpeg/bin'
