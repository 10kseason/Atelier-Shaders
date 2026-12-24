"""Build the shader pack zips into dist/. Usage: python tools/pack.py"""
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PACKS = {"standard": "LunaAtelier-Shader-1.2.zip", "ultra": "LunaAtelier-Shader-Ultra-1.4.1.zip"}

out = ROOT / "dist"
out.mkdir(exist_ok=True)
for folder, name in PACKS.items():
    base = ROOT / folder
    files = {p.relative_to(base): p for p in sorted(base.rglob("*")) if p.is_file()}
    files[Path("LICENSE.txt")] = ROOT / "LICENSE"
    stamp = (2026, 12, 24 if folder == "ultra" else 23, 0, 0, 0)
    with zipfile.ZipFile(out / name, "w", zipfile.ZIP_DEFLATED) as z:
        # Keep Standard 1.2's archive order. Ultra 1.4.1 includes explicit folder entries.
        if folder == "ultra":
            for directory in ("shaders/", "shaders/lang/", "shaders/lib/"):
                z.writestr(zipfile.ZipInfo(directory, stamp), b"")
            files = dict(sorted(files.items(), key=lambda item: tuple(s.lower() for s in item[0].parts)))
        for path, f in files.items():
            info = zipfile.ZipInfo(path.as_posix(), stamp)
            info.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(info, f.read_bytes())
    print(name, len(files), "files")
