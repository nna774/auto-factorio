"""書き出しをせずに、今の記録で動画を作ったら何分になるかを見積もる。

make_video.py と同じ場面割りで、
  - セリフ部: VOICEVOX の audio_query が返す音素の長さの合計 ÷ 話速 ＋ 0.4 秒（narration_clip の余白）
  - 操作部: カメラのコマの間隔から make_video.frame_durations をそのまま使う
を足す。VOICEVOX が起きていなければ、セリフは文字数 × CHAR_SECONDS で代える。

使い方: python3 video/estimate.py [epNN]   （省略時は logs/current-episode の話）
"""
import argparse
import json
import urllib.error
import urllib.parse
import urllib.request

import make_video as mv
import yomi

SPEED_SCALE = 1.15  # make_video.tts と同じ話速
TAIL = 0.4  # narration_clip が音声の後ろに足す秒数
CHAR_SECONDS = 0.143  # 第1〜2話の実測（音声の秒 ÷ セリフの文字数）。VOICEVOX が無い時だけ使う


def voice_seconds(text):
    q = json.load(urllib.request.urlopen(urllib.request.Request(
        f"{mv.VOICEVOX}/audio_query?" + urllib.parse.urlencode({"text": yomi.apply(text), "speaker": mv.SPEAKER}),
        method="POST"), timeout=10))
    total = q["prePhonemeLength"] + q["postPhonemeLength"]
    for ap in q["accent_phrases"]:
        for m in ap["moras"]:
            total += (m.get("consonant_length") or 0) + m["vowel_length"]
        if ap.get("pause_mora"):
            total += ap["pause_mora"]["vowel_length"]
    return total / SPEED_SCALE


def mmss(s):
    s = round(s)
    return f"{s // 60}分{s % 60:02d}秒"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("episode", nargs="?", default=None)
    args = ap.parse_args()
    ep = args.episode or (mv.ROOT / "logs" / "current-episode").read_text().strip()

    events = [json.loads(l) for l in (mv.ROOT / "logs" / ep / "timeline.jsonl").read_text().splitlines()]
    frames = sorted((int(p.stem), p) for p in (mv.FRAMES / ep).glob("*.png"))
    says = [ev for ev in events if ev["event"] == "say"]
    idle = mv.idle_spans(events)

    try:
        voice = [voice_seconds(s["text"]) for s in says]
        how = "VOICEVOX の audio_query"
    except (urllib.error.URLError, OSError):
        voice = [len(s["text"]) * CHAR_SECONDS for s in says]
        how = f"文字数 × {CHAR_SECONDS} 秒（VOICEVOX に届かない）"
    talk = sum(voice) + TAIL * len(says)

    action = 0.0
    for i, sc in enumerate(says):
        end = says[i + 1]["tick"] if i + 1 < len(says) else (frames[-1][0] if frames else sc["tick"])
        moving = [f for f in frames if sc["tick"] < f[0] <= end]
        if len(moving) >= 2:
            spans = [s for s in idle if s[1] > sc["tick"] and s[0] < end]
            action += sum(mv.frame_durations(moving, spans))

    print(f"{ep}: 今の見込み {mmss(talk + action)}（セリフ {mmss(talk)}＋操作 {mmss(action)}）")
    print(f"  say {len(says)} 個・{sum(len(s['text']) for s in says)} 文字、セリフの長さは {how}")


if __name__ == "__main__":
    main()
