"""Build the shader pack zips into dist/. Usage: python tools/pack.py"""
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PACKS = {"standard": "LunaAtelier-Shader-1.2.zip", "ultra": "LunaAtelier-Shader-Ultra-1.6.0.zip"}

out = ROOT / "dist"
out.mkdir(exist_ok=True)
for folder, name in PACKS.items():
    base = ROOT / folder
    files = {p.relative_to(base): p for p in sorted(base.rglob("*")) if p.is_file()}
    files[Path("LICENSE.txt")] = ROOT / "LICENSE"
    stamp = (2026, 12, 31, 15, 0, 52) if folder == "ultra" else (2026, 12, 23, 0, 0, 0)
    with zipfile.ZipFile(out / name, "w", zipfile.ZIP_DEFLATED) as z:
        # Preserve the 1.6.0 asset's sorted paths, timestamp and Windows ZIP metadata.
        if folder == "ultra":
            directories = {parent.as_posix() + "/" for p in files for parent in p.parents if parent != Path(".")}
            for directory in sorted(directories):
                info = zipfile.ZipInfo(directory, stamp)
                info.create_system = 0
                info.external_attr = (0o40775 << 16) | 0x10
                z.writestr(info, b"", compress_type=zipfile.ZIP_DEFLATED)
            files = dict(sorted(files.items(), key=lambda item: item[0].as_posix()))
        for path, f in files.items():
            info = zipfile.ZipInfo(path.as_posix(), stamp)
            if folder == "ultra":
                info.create_system = 0
            info.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(info, f.read_bytes())
    print(name, len(files), "files")
