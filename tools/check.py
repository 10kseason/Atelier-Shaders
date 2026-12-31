"""Compile the base option sets, Ultra presets and LunaSR combinations.

Usage: python tools/check.py        (needs glslangValidator on PATH)
"""
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
STAGE = {".vsh": "vert", ".fsh": "frag", ".csh": "comp"}
# Iris supplies these. The numbers only need to differ from each other.
MACROS = ["CAT_THE_END 9", "MC_RENDER_STAGE_TERRAIN_SOLID 8", "MC_RENDER_STAGE_TERRAIN_CUTOUT 9",
          "MC_RENDER_STAGE_TERRAIN_CUTOUT_MIPPED 10", "MC_RENDER_STAGE_TERRAIN_TRANSLUCENT 11"]
SWITCHES = "SHADOWS LAMP_FLICKER HELD_LIGHT SNOW_DUST PUDDLES SWAY VILLAGE_TOUCH TAA VIGNETTE RT_REFLECT AUTO_EXPOSURE PBR RAIN_RINGS WINDOW_FX WET_WALLS CLOUD_SHADOWS SNOW_CAPS CAUSTICS GEAR_METAL"
LIGHT = {"AO_SAMPLES": 0, "REFLECTIONS": 1, "LIGHTSHAFTS": 0, "CLOUDS": 1}
SETS = {"default": {}, "light": {"SHADOWS": None, **LIGHT},
        "off": {**dict.fromkeys(SWITCHES.split()), **LIGHT, "REFLECTIONS": 0, "CLOUDS": 0, "METEORS": 0, "SNOWFALL": 0}}


def expand(path, base):
    for line in path.read_text("utf8").splitlines():
        m = re.match(r'\s*#include "(.+)"', line)
        if m:
            yield from expand(base / m[1].lstrip("/"), base)
        else:
            yield line


failed = total = 0
with tempfile.TemporaryDirectory() as tmp:
    for pack in ("standard", "ultra"):
        base = ROOT / pack / "shaders"
        variants = SETS.copy()
        if pack == "ultra":
            # The default settings leave the advanced optics code out of the shader.
            props = (base / "shaders.properties").read_text("utf8")
            for preset in ("EASY", "MAXFAST", "MAX", "PHOTO"):
                match = re.search(rf"^profile\.{preset}\s*=\s*(.+)$", props, re.M)
                if not match:
                    raise ValueError(f"Missing Ultra profile: {preset}")
                variants[preset] = dict(pair.split("=", 1) for pair in match[1].split())
            variants["MAX_SR"] = dict(variants["MAX"], LUNA_SR="4", LUNA_FX="1")
            variants["MAXFAST_SR"] = dict(variants["MAXFAST"], LUNA_SR="2", LUNA_FX="0")
        for f in sorted(p for p in base.iterdir() if p.suffix in STAGE):
            for name, options in variants.items():
                head, *body = expand(f, base)
                text = "\n".join(body)
                for key, value in options.items():
                    line = "" if value is None else f"#define {key} {value}"
                    text = re.sub(rf"^#define {key}\b.*$", line, text, flags=re.M)
                    if key in ("shadowMapResolution", "shadowDistance"):
                        text = re.sub(rf"^(const (?:int|float) {key} = )[^;]+;",
                                      lambda m: m[1] + value + ";", text, flags=re.M)
                src = Path(tmp) / ("s." + STAGE[f.suffix])
                src.write_text("\n".join([head, *("#define " + m for m in MACROS), text]), "utf8")
                run = subprocess.run(["glslangValidator", str(src)], capture_output=True, text=True)
                total += 1
                if run.returncode:
                    failed += 1
                    print(pack, f.name, name, *[l for l in run.stdout.splitlines() if "ERROR" in l][:3], sep="\n  ")
print(f"{total} compiled, {failed} failed")
sys.exit(bool(failed))
