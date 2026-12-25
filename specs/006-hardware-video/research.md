# Research: Hardware Video

Trial on 2026-12-25: headless Chrome 159 (same Chromium major version as Dia 1.62.1), throwaway profile, one public YouTube video at 1080p60, M1 Max. CPU is the page process over 12 s, as a share of one core.

| Variant | Runs | Page memory | CPU | GPU process |
|---|---|---|---|---|
| Stock (AV1) | 2 | 317, 321 MB | 40, 40% | 111, 107 MB |
| AV1 refused in the page (VP9) | 2 | 223, 219 MB | 6, 6% | 84, 86 MB |
| AV1 and VP9 refused (H.264) | 1 | 255 MB | 5% | 84 MB |
| Stock at 720p60 (AV1) | 1 | 257 MB | 20% | 94 MB |
| `--js-flags=--optimize-for-size` | 1 | 298 MB | 44% | 111 MB |
| `--mse-video-buffer-size-limit-mb=30` | 1 | 306 MB | 37% | 112 MB |
| `--disable-features=Dav1dVideoDecoder` | 1 | 313 MB, still AV1 | 42% | 109 MB |
| YouTube's `yt-player-av1-pref` = 480 | 2 | 388, 382 MB, still AV1 | 45, 45% | 112, 117 MB |

**Decision**: refuse AV1 from inside YouTube pages. A small extension bundled by the patch does it at document start, loaded with `--load-extension`. Dia 1.62.1 loads it, enabled, in both profiles.

**Rejected**: the buffer cap (YouTube only buffers about 25 s), the decoder flag and YouTube's preference (both ignored).

**Not covered**: AV1-only sites are untouched because the script runs on YouTube only.
