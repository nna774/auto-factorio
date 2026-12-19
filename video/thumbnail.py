"""サムネイルを作る: ゲーム画面＋つむぎ立ち絵＋タイトル文字。
使い方: python3 video/thumbnail.py <背景のフレーム png> <out.png> <大見出し> [小見出し]
"""
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
W, H = 1280, 720


def main():
    bg, out, title = sys.argv[1], sys.argv[2], sys.argv[3]
    sub = sys.argv[4] if len(sys.argv) > 4 else ""
    work = Path(out).with_suffix(".text.png")
    work.parent.mkdir(parents=True, exist_ok=True)  # 出力先が無いと textpng が落ちる
    items = [{"text": title, "x": 40, "y": 420, "size": 70, "color": [1, 0.92, 0.3, 1], "bg": [0.08, 0.04, 0.12, 0.82],
              "maxWidth": 760}]
    if sub:
        items.append({"text": sub, "x": 40, "y": 335, "size": 38, "color": [1, 1, 1, 1], "bg": [0.85, 0.3, 0.45, 0.9],
                      "maxWidth": 760})
    subprocess.run([str(ROOT / "bin" / "textpng"), str(work), str(W), str(H)], input=json.dumps(items).encode(),
                   check=True)
    tachie = ROOT / "assets" / "tsumugi" / "frames" / "eye-open_mouth-open.png"
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", bg, "-i", str(tachie), "-i", str(work), "-filter_complex",
                    f"[0]scale={W}:{H},eq=brightness=-0.08:saturation=1.2[b];[1]scale=-1:700[t];"
                    f"[b][t]overlay=W-w+20:H-h+40[c];[c][2]overlay", "-frames:v", "1", out], check=True)
    work.unlink()


if __name__ == "__main__":
    main()
