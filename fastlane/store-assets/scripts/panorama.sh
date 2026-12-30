#!/usr/bin/env bash
# Render a connected screenshot set (one wide design cut into N screenshots).
# usage: panorama.sh <WxH> <out_dir> <spec.json> [name_prefix]
#   Play phone: panorama.sh 1080x1920 out/en/phone spec.en.json phone
#   iPhone 6.9": panorama.sh 1320x2868 out/en/iphone-large spec.en.json shot
# Image paths in the spec are relative to the spec file. Writes <prefix>_NN.png (no alpha)
# and preview/strip.png, the set side by side as a store shows it.
set -euo pipefail
SIZE=${1:?size WxH}; OUT=${2:?out dir}; SPEC=${3:?spec.json}; PREFIX=${4:-phone}
W=${SIZE%x*}; H=${SIZE#*x}
. "$(dirname "$0")/lib.sh"
CHROME=$(find_chrome) || exit 1
HERE=$(cd "$(dirname "$0")/../templates" && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
mkdir -p "$OUT/preview"
N=$(python3 -I - "$SPEC" "$HERE/panorama.html" "$TMP/page.html" "$W" "$H" <<'PY'
import json, os, pathlib, sys
spec_path, template, page, w, h = sys.argv[1:]
spec = json.load(open(spec_path, encoding="utf-8"))
base = os.path.dirname(os.path.abspath(spec_path))
for layer in spec.get("layers", []):
    if "src" in layer:
        p = os.path.join(base, layer["src"])
        if not os.path.isfile(p):
            sys.exit("missing image: " + p)
        layer["src"] = pathlib.Path(p).as_uri()
spec["size"] = [int(w), int(h)]
data = json.dumps(spec).replace("</", "<\\/")
html = open(template, encoding="utf-8").read().replace("/*SPEC*/", "window.SPEC=" + data + ";")
open(page, "w", encoding="utf-8").write(html)
print(len(spec["screens"]))
PY
)
FILES=()
for ((i=0; i<N; i++)); do
  F=$(printf "%s/%s_%02d.png" "$OUT" "$PREFIX" $((i+1)))
  chrome_headless \
    --allow-file-access-from-files --virtual-time-budget=4000 \
    --window-size="$W,$((H+200))" --screenshot="$TMP/shot.png" "file://$TMP/page.html?i=$i" >/dev/null 2>&1
  ffmpeg -nostdin -v error -y -i "$TMP/shot.png" -vf "crop=$W:$H:0:0" -pix_fmt rgb24 -frames:v 1 "$F"
  FILES+=("$F"); echo "wrote $F"
done
ARGS=(); for f in "${FILES[@]}"; do ARGS+=(-i "$f"); done
if [ "$N" -gt 1 ]; then
  FC=""; L=""; for ((i=0; i<N; i++)); do FC+="[$i:v]scale=-2:960,pad=iw+24:ih:12:0:white[v$i];"; L+="[v$i]"; done
  ffmpeg -nostdin -v error -y "${ARGS[@]}" -filter_complex "${FC}${L}hstack=inputs=$N" -frames:v 1 "$OUT/preview/strip.png"
  echo "wrote $OUT/preview/strip.png"
fi
