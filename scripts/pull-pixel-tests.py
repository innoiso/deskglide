#!/usr/bin/env python3
"""Copy only explicit DeskGlide test files and verify matching hashes. Debug builds only."""
import argparse
from hashlib import sha256
import os
from pathlib import Path
import re
import subprocess
import sys

parser = argparse.ArgumentParser()
parser.add_argument("output", type=Path, help="New local destination directory")
args = parser.parse_args()
serial = os.environ.get("ANDROID_SERIAL")
if not serial:
    sys.exit("Set ANDROID_SERIAL to the authorized Android device.")
os.umask(0o077)
adb = ["adb", "-s", serial]
package = ["run-as", "com.innoiso.deskglide"]


def run(*command):
    return subprocess.run(adb + list(command), stdout=subprocess.PIPE, check=True).stdout


if run("shell", "am", "get-current-user").strip() != b"0":
    sys.exit("Select the personal profile.")
run("shell", *package, "id")
known = ["files/last-test.txt", "no_backup/last-camera-check.mp4"]
directory = "no_backup/tests"
paths = run("shell", *package, "find", "no_backup", "files", "-type", "f").decode().splitlines()
selected = sorted(p for p in paths if p in known or re.fullmatch(
    directory + r"/test-[0-9a-f-]{36}\.(txt|mp4)", p))
if not selected:
    sys.exit("No saved tests. Run a 10s test in the app first.")
args.output.mkdir(parents=True, exist_ok=False)
with (args.output / "SHA256SUMS.txt").open("x") as manifest:
    for name in selected:
        target = args.output / Path(name).name
        expected = run("shell", *package, "sha256sum", name).decode().split()[0]
        data = run("exec-out", *package, "cat", name)
        digest = sha256(data).hexdigest()
        if digest != expected:
            sys.exit("Copy did not match. Finish recording before transferring.")
        with target.open("xb") as file:
            file.write(data)
        print(f"{digest}  {target.name}", file=manifest)
        print(f"Verified {target.name} ({len(data)} bytes)")
