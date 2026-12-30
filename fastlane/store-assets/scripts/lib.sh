#!/usr/bin/env bash
# Portable helpers sourced by the other scripts. Works on macOS and Linux.
# Needs: bash, python3, ffmpeg + ffprobe, and Chrome/Chromium for rendering (not needed by validate.sh or icon.sh).
# Env: CHROME=/path/to/chrome overrides detection. CHROME_FLAGS="..." adds flags (defaults to --no-sandbox when run as root, e.g. in Docker/CI).

# Pixel width / height of a PNG or JPEG.
img_w(){ ffprobe -v error -select_streams v:0 -show_entries stream=width  -of csv=p=0 "$1"; }
img_h(){ ffprobe -v error -select_streams v:0 -show_entries stream=height -of csv=p=0 "$1"; }

# "yes" if a PNG has an alpha channel (RGBA, gray+alpha, or tRNS transparency), else "no". JPEG is always "no".
img_alpha(){
  python3 -I - "$1" <<'PY'
import struct, sys
d = open(sys.argv[1], "rb").read()
if d[:8] != b"\x89PNG\r\n\x1a\n":
    print("no"); sys.exit()
pos, ct, trns = 8, None, False
while pos + 8 <= len(d):
    n, t = struct.unpack(">I4s", d[pos:pos + 8])
    if t == b"IHDR": ct = d[pos + 8 + 9]
    elif t == b"tRNS": trns = True
    elif t in (b"IDAT", b"IEND"): break
    pos += 12 + n
print("yes" if ct in (4, 6) or trns else "no")
PY
}

# File size in bytes / whole KiB (wc works the same on macOS and Linux, unlike stat).
file_bytes(){ wc -c < "$1" | tr -d ' '; }
file_kb(){ echo $(( $(file_bytes "$1") / 1024 )); }

# Locate a Chrome-family browser.
find_chrome(){
  if [ -n "${CHROME:-}" ]; then echo "$CHROME"; return 0; fi
  local c
  for c in google-chrome google-chrome-stable chromium chromium-browser chrome microsoft-edge; do
    command -v "$c" && return 0
  done
  for c in "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
           "/Applications/Chromium.app/Contents/MacOS/Chromium" \
           "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge"; do
    [ -x "$c" ] && { echo "$c"; return 0; }
  done
  echo "No Chrome or Chromium found. Install one, or set CHROME=/path/to/chrome" >&2
  return 1
}
if [ -z "${CHROME_FLAGS+x}" ]; then
  if [ "$(id -u)" = 0 ]; then CHROME_FLAGS="--no-sandbox"; else CHROME_FLAGS=""; fi
fi

# chrome_headless <extra chrome args...>   (CHROME must be set, e.g. CHROME=$(find_chrome))
chrome_headless(){
  # shellcheck disable=SC2086
  "$CHROME" $CHROME_FLAGS --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 "$@" >/dev/null 2>&1
}
