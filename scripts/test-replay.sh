#!/bin/bash
# Local, explicit recording only. No camera, network or system cursor.
set -euo pipefail
umask 077
unset GLIDE_EXPECT_MOTION
[[ $# -ge 1 && $# -le 2 && -f "$1" ]] || { echo "Usage: $0 path/to/test.mp4 [--motion]" >&2; exit 2; }
case "${2:-}" in --motion) export GLIDE_EXPECT_MOTION=1 ;; "") ;; *) exit 2 ;; esac
source_file="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
cd "$(dirname "$0")/.."
mkdir -p test-results
luma="$(mktemp "$PWD/test-results/replay.XXXXXXXX")"
trap 'rm -f "$luma"' EXIT
size="$(ffprobe -v error -protocol_whitelist file -select_streams v:0 -show_entries stream=width,height -of default=nw=1:nk=1 "$source_file" | paste -sd x -)"
[[ "$size" == 160x160 ]] || { echo "Expected a 160×160 tracker clip." >&2; exit 2; }
ffmpeg -v error -nostdin -protocol_whitelist file -noautorotate -i "$source_file" -map 0:v:0 -an -vf extractplanes=y -fps_mode passthrough -frames:v 1201 -pix_fmt gray -f rawvideo - > "$luma"
GLIDE_REPLAY_LUMA="$luma" swift test -j 3 --filter RecordingTests
