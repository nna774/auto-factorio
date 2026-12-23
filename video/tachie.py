"""立ち絵の差分（目 × 口）を合成して assets/<話し手>/frames/ に書き出す。
使い方: python3 video/tachie.py [tsumugi|zundamon]
"""
import json
import subprocess
import sys
from pathlib import Path

from cast import CAST

ROOT = Path(__file__).resolve().parent.parent
WHO = sys.argv[1] if len(sys.argv) > 1 else "tsumugi"
C = CAST[WHO]
PARTS = ROOT / "assets" / WHO / "parts"
OUT = ROOT / "assets" / WHO / "frames"
OUT_H = 440


def compose(eye, mouth, out):
    layers = json.loads((PARTS / "layers.json").read_text())
    parts = []
    for L in reversed(layers):  # 下から上へ
        folder = L["path"].split("/")[0]
        if folder == "!目":
            use = L["name"] == eye
        elif folder == "!口":
            use = L["name"] == mouth
        elif folder in C["show"]:
            use = L["name"] == C["show"][folder]
        else:
            use = not L["hidden"] and not L["folder_hidden"]
        if use:
            parts.append({"path": str(PARTS / f'{L["id"]}.png'), "x": L["x"], "y": L["y"]})
    subprocess.run([str(ROOT / "bin" / "compose"), str(out), *map(str, C["size"]), *map(str, C["crop"]), str(OUT_H)],
                   input=json.dumps(parts).encode(), check=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for ek, eye in C["eyes"].items():
        for mk, mouth in C["mouths"].items():
            compose(eye, mouth, OUT / f"eye-{ek}_mouth-{mk}.png")
    print("done", sorted(p.name for p in OUT.glob("*.png")))


if __name__ == "__main__":
    main()
