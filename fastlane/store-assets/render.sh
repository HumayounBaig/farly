#!/usr/bin/env bash
# Re-render every store screenshot from spec.*.json into the fastlane folders.
# Needs ffmpeg, python3 and Chrome. Renderer: github.com/mrazam110/store-asset-skills (MIT).
set -euo pipefail
cd "$(dirname "$0")"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
IOS=../screenshots/en-US; AND=../metadata/android/en-US/images
r(){ bash scripts/panorama.sh "$1" "$T/$2" "spec.$3.json" "$4" >/dev/null; mkdir -p "$5"; cp "$T/$2"/*.png "$5/"; }
r 1320x2868 a ios iphone69 "$IOS" & p1=$!
r 1206x2622 b ios iphone63 "$IOS" & p2=$!
r 2064x2752 c ipad ipad13 "$IOS" & p3=$!
wait $p1; wait $p2; wait $p3
r 1080x1920 d android phone "$AND/phoneScreenshots" & p1=$!
r 1080x1920 e tablet tablet "$AND/tenInchScreenshots" & p2=$!
wait $p1; wait $p2
echo done
