# bridge/third_party: vendored single-file audio decoders

Added for the chart maker's TIMING mode (card audio-decode, human OK
2026-11-06): the bridge decodes whole songs to PCM itself, so players do
not need ffmpeg. Each library is one file, vendored verbatim from its
official repository and pinned to an exact commit. They are compiled by
the engine/godot Makefile into the bridge library, with warnings off
(`decoders.c` is the only file compiled from here that is ours).

| File | Upstream | Commit | Version | Licence |
|---|---|---|---|---|
| `stb_vorbis.c` | github.com/nothings/stb | `1ee679ca2ef753a528db5ba6801e1067b40481b8` (2021-07-12) | v1.22 | public domain (dual: MIT at end of file) |
| `dr_mp3.h` | github.com/mackron/dr_libs | `aec2dd20667f54acfdb66031217df6d240f56c52` (2026-10-30) | 0.7.4 | public domain (dual: MIT-0) |
| `dr_wav.h` | github.com/mackron/dr_libs | `35b5c392cc15456736c440a68dbe073178bbffe0` (2026-10-30) | 0.14.6 | public domain (dual: MIT-0) |

Licence lines, quoted from the files themselves:

- `stb_vorbis.c`, line 1: `// Ogg Vorbis audio decoder - v1.22 - public
  domain` (full licence text at the end of the file).
- `dr_mp3.h`, line 5: `MP3 audio decoder. Choice of public domain or
  MIT-0. See license statements at the end of this file.`
- `dr_wav.h`, line 5: `WAV audio loader and writer. Choice of public
  domain or MIT-0. See license statements at the end of this file.`

`decoders.h` / `decoders.c` are our glue: one `tp_decode` call over all
three, each decoding to mono float32 (the mean of the channels), and
`tp_decode_stereo`, the same keeping left and right (for the time stretch).
