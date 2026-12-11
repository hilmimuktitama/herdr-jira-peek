#!/usr/bin/env python3
from pathlib import Path
import re
import sys
ROOT = Path(__file__).resolve().parent.parent
ERRORS: list[str] = []
def check(cond: bool, msg: str) -> None:
    if not cond:
        ERRORS.append(msg)
manifest = (ROOT / "herdr-plugin.toml").read_text(encoding="utf-8")
check("[[link_handlers]]" not in manifest, "JT-002 violation: herdr-plugin.toml must not declare implicit [[link_handlers]]")
check('id = "viewer"' in manifest, "herdr-plugin.toml must declare viewer pane")
check('id = "viewer-popup"' in manifest, "herdr-plugin.toml must declare viewer-popup pane")
fd_path = ROOT / "docs/FEATURE-DICTIONARY.md"
check(fd_path.is_file(), "docs/FEATURE-DICTIONARY.md is missing")
if fd_path.is_file():
    fd = fd_path.read_text(encoding="utf-8")
    ids = re.findall(r"\*\*(JT-\d{3})\*\*", fd)
    check(len(ids) >= 15, f"Expected >= 15 JT-* contracts, found {len(ids)}")
    check(len(ids) == len(set(ids)), "Duplicate JT-* contract IDs in docs/FEATURE-DICTIONARY.md")
rfc_path = ROOT / "docs/RUST-BACKEND-RFC.md"
check(rfc_path.is_file(), "docs/RUST-BACKEND-RFC.md is missing")
viewer_sh = (ROOT / "scripts/viewer.sh").read_text(encoding="utf-8")
check("ctrl-b:" not in viewer_sh, "JT-011 violation: ctrl-b collides with Herdr default prefix")
check("ctrl-m:" not in viewer_sh, "JT-011 violation: ctrl-m collides with Enter")
check("alt-b:" in viewer_sh, "Expected alt-b binding for copy-branch in scripts/viewer.sh")
check("alt-m:" in viewer_sh, "Expected alt-m binding for copy-markdown in scripts/viewer.sh")
if ERRORS:
    for err in ERRORS:
        print(f"FAIL: {err}", file=sys.stderr)
    sys.exit(1)
print("ok - doc-lint passed")
