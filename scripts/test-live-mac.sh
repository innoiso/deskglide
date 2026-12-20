#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build-mac.sh LiveCameraCheck
mkdir -p test-results
report="$PWD/test-results/mac-$(date +%Y%m%d-%H%M%S).json"
echo "Camera check: hold the scene still for 6 seconds, then slide a printed page sideways for 4 seconds."
open -n -W "$PWD/build/DeskGlide Camera Check.app" --args --result "$report"
if [ ! -s "$report" ]; then echo "Missing camera report." >&2; exit 1; fi
python3 scripts/evaluate-trial.py "$report" "$@"
