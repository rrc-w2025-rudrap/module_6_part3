import os
import re
import shutil
import sys
from pathlib import Path

source, destination = map(Path, sys.argv[1:])
prefix = os.environ["IMAGE_PREFIX"].lower()
revision = os.environ["GITHUB_SHA"]
if not re.fullmatch(r"[0-9a-f]{40}", revision):
    raise SystemExit("GITHUB_SHA must be a full Git commit SHA")

expected = {"backend", "transactions", "studentportfolio", "syncer"}
seen = set()
pattern = re.compile(rf"(?m)^(\s*image:\s*{re.escape(prefix)})([\w-]+):\S+$")


def retag(match):
    seen.add(match[2])
    return f"{match[1]}{match[2]}:{revision}"


manifests = {
    path.name: pattern.sub(retag, path.read_text(encoding="utf-8"))
    for path in source.glob("*.yaml")
}
if seen != expected:
    raise SystemExit(f"Unexpected app images: found {sorted(seen)}, expected {sorted(expected)}")

if destination.exists():
    shutil.rmtree(destination)
destination.mkdir(parents=True)
for name, contents in sorted(manifests.items()):
    (destination / name).write_text(contents, encoding="utf-8")
