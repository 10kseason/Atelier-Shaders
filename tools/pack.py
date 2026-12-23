"""Build the shader pack zips into dist/. Usage: python tools/pack.py"""
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PACKS = {"standard": "LunaAtelier-Shader-1.2.zip", "ultra": "LunaAtelier-Shader-Ultra-1.2.1.zip"}

out = ROOT / "dist"
out.mkdir(exist_ok=True)
for folder, name in PACKS.items():
    files = sorted(p for p in (ROOT / folder).rglob("*") if p.is_file())
    with zipfile.ZipFile(out / name, "w", zipfile.ZIP_DEFLATED) as z:
        for f in files:
            info = zipfile.ZipInfo(f.relative_to(ROOT / folder).as_posix(), (2026, 12, 23, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(info, f.read_bytes())
        info = zipfile.ZipInfo("LICENSE.txt", (2026, 12, 23, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        z.writestr(info, (ROOT / "LICENSE").read_bytes())
    print(name, len(files) + 1, "files")
