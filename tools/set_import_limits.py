"""The .import files are not in git, so a fresh clone imports textures at full size (a different look, and a game zip over GitHub's 100 MB limit).
tools/import_limits.txt lists the textures that are limited; every other house-kit texture is limited to 256 px too. Run:
    godot --headless --import
    python -I tools/set_import_limits.py
    godot --headless --import
"""
import glob, os, re

root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
wanted = {}
for line in open(os.path.join(root, "tools", "import_limits.txt"), encoding="utf-8"):
    if line.strip():
        limit, path = line.strip().split(" ", 1)
        wanted[os.path.normpath(os.path.join(root, path))] = limit
for pat in ("*.png.import", "*.jpg.import"):
    for f in glob.glob(os.path.join(root, "assets", "house_kit", pat)):
        wanted.setdefault(os.path.normpath(f), "256")
changed = missing = 0
for f, limit in wanted.items():
    if not os.path.exists(f):
        missing += 1
        continue
    s = open(f, encoding="utf-8", newline="").read()
    t = re.sub(r"process/size_limit=\d+", "process/size_limit=" + limit, s)
    if t != s:
        open(f, "w", encoding="utf-8", newline="").write(t)
        changed += 1
print("texture limits: %d import files changed, %d listed files not found" % (changed, missing))
