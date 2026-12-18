"""つむぎ立ち絵の差分（目 × 口）を合成して assets/tsumugi/frames/ に書き出す。"""
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PARTS = ROOT / "assets" / "tsumugi" / "parts"
OUT = ROOT / "assets" / "tsumugi" / "frames"
CANVAS = (2037, 4084)
CROP = (300, 80, 1400, 1450)  # 胸から上
OUT_H = 440

EYES = {"open": "*普通", "closed": "*綴じ"}
MOUTHS = {"closed": "*綴じ　にこ", "half": "*う", "open": "*あ"}


def compose(eye, mouth, out):
    layers = json.loads((PARTS / "layers.json").read_text())
    parts = []
    for L in reversed(layers):  # 下から上へ
        folder = L["path"].split("/")[0]
        if folder == "!目":
            use = L["name"] == eye
        elif folder == "!口":
            use = L["name"] == mouth
        else:
            use = not L["hidden"] and not L["folder_hidden"]
        if use:
            parts.append({"path": str(PARTS / f'{L["id"]}.png'), "x": L["x"], "y": L["y"]})
    subprocess.run([str(ROOT / "bin" / "compose"), str(out), *map(str, CANVAS), *map(str, CROP), str(OUT_H)],
                   input=json.dumps(parts).encode(), check=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for ek, eye in EYES.items():
        for mk, mouth in MOUTHS.items():
            compose(eye, mouth, OUT / f"eye-{ek}_mouth-{mk}.png")
    print("done", sorted(p.name for p in OUT.glob("*.png")))


if __name__ == "__main__":
    main()
