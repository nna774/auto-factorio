"""書き出した動画に BGM を重ねる。曲はループし、ナレーション中は自動で音量が下がる。

  python3 video/bgm.py <in.mp4> <bgm.mp3> <out.mp4> [--level -28] [--duration 秒]

--level は BGM の目標ラウドネス（LUFS）。小さいほど静か。
"""
import argparse
import os
import subprocess
from pathlib import Path


def duration(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(path)],
                         capture_output=True, text=True, check=True).stdout
    return float(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("bgm")
    ap.add_argument("out")
    ap.add_argument("--level", type=float, default=-28)
    ap.add_argument("--duration", type=float, default=None)
    args = ap.parse_args()

    total = args.duration or duration(args.video)
    fade = min(3.0, total / 10)
    graph = (
        # フェードは BGM だけにかけ、最後のセリフの音量は変えない。
        f"[1:a]loudnorm=I={args.level}:TP=-3,afade=in:d={fade},afade=out:st={total - fade:.3f}:d={fade}[b];"
        "[0:a]asplit[n1][n2];"
        # ナレーションの音を合図に BGM を絞る（ダッキング）。
        "[b][n1]sidechaincompress=threshold=0.02:ratio=6:attack=80:release=700[bd];"
        "[n2][bd]amix=inputs=2:duration=first:normalize=0[a]"
    )
    # 見ている途中の動画を壊さないよう、別名で作ってから入れ替える
    out = Path(args.out)
    part = out.with_name(f"{out.stem}.part{out.suffix}")
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", args.video, "-stream_loop", "-1", "-i", args.bgm,
                    "-filter_complex", graph, "-map", "0:v", "-map", "[a]", "-t", f"{total:.3f}",
                    "-c:v", "copy", "-c:a", "aac", "-b:a", "192k", "-ar", "48000", str(part)], check=True)
    os.replace(part, out)


if __name__ == "__main__":
    main()
