#!/usr/bin/env python3
"""Extract inline JavaScript from index.html and validate it with Node."""
from pathlib import Path
import re
import subprocess
import tempfile

html = Path("index.html").read_text(encoding="utf-8")
scripts = re.findall(r"<script(?![^>]*\\bsrc=)[^>]*>([\\s\\S]*?)</script>", html, re.IGNORECASE)
if not scripts:
    raise SystemExit("No inline JavaScript blocks found in index.html")

with tempfile.TemporaryDirectory(prefix="sharm-cruise-check-") as tmp:
    for number, source in enumerate(scripts, start=1):
        path = Path(tmp) / f"inline-{number}.js"
        path.write_text(source, encoding="utf-8")
        subprocess.run(["node", "--check", str(path)], check=True)

print(f"Syntax OK: {len(scripts)} inline JavaScript block(s)")
