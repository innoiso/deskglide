#!/usr/bin/env python3
"""Evaluate numeric camera results. Never accepts pictures or video."""
import argparse
import json
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("report", type=Path)
parser.add_argument("--capture-only", action="store_true", help="Require capture and release only")
args = parser.parse_args()
data = json.loads(args.report.read_text())
print(args.report)
print(json.dumps(data, indent=2))
elapsed = data["seconds"]
fps = (data["frames"]-1) / elapsed if elapsed > 0 else 0
checks = {
    "live frames": data["frames"] >= 90 and data["processed"] == data["frames"] and elapsed >= 9.9 and fps >= 10,
    "shutdown": data["stopped"] and not data.get("error"),
    "still drift": data["stillFrames"] >= 25 and data["validStill"] >= data["stillFrames"]*.75 and data["stillPath"] <= 3,
    "movement observed": data["validMotion"] >= 8 and data["motionPath"] >= 4,
    "synthetic (+7, -5) control on a live frame": data.get("controlError", float("inf")) <= .6
}
print(f"{fps:.1f} fps")
for name, passed in checks.items():
    print("PASS" if passed else "UNVERIFIED/FAIL", name)
required = ["live frames","shutdown"] if args.capture_only else checks.keys()
raise SystemExit(0 if all(checks[name] for name in required) else 1)
