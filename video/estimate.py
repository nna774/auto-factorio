"""書き出しをせずに、今の記録で動画を作ったら何分になるかを見積もる。

make_video.py と同じ場面割りで、
  - セリフ部: 読み置き換え後の文字列から音声の秒数を見積もり（text_seconds）、0.4 秒（narration_clip の余白）を足す
  - 操作部: カメラのコマの間隔から make_video.frame_durations をそのまま使う
を足す。--voicevox を付けると、セリフ部を VOICEVOX の audio_query が返す音素の長さで出す（参考用）。

使い方: python3 video/estimate.py [epNN] [--voicevox]   （話数の省略時は logs/current-episode の話）
"""
import argparse
import json
import re
import urllib.error
import urllib.parse
import urllib.request

import make_video as mv
import yomi

SPEED_SCALE = 1.15  # make_video.tts と同じ話速
TAIL = 0.4  # narration_clip が音声の後ろに足す秒数
# 第1〜3話のセリフ 164 本の音声の長さ（話速 1.15）に最小二乗で合わせた秒数。
# 漢字は読みの長さが分からないので平均で持つ。セリフが増えたら scratch で回帰し直してよい。
PER_KANA = 0.088  # かな 1 字（拗音の小書きは前の字と 1 拍なので数えない。っ・ん・ー は数える）
PER_KANJI = 0.164
PER_ALNUM = 0.164  # 読み辞書で置き換わらずに残った英数字
PER_PAUSE = 0.523  # 、と文中の。！？…（文末の分は無音にならない）
PER_LINE = 0.448
SMALL_KANA = set("ゃゅょぁぃぅぇぉゎャュョァィゥェォヮ")


def text_seconds(text):
    """VOICEVOX を呼ばずに、セリフの文字列から音声の秒数を見積もる。"""
    t = yomi.apply(text)
    kana = sum(1 for c in t if "\u3041" <= c <= "\u30ff" and c not in SMALL_KANA and c != "・")
    kanji = sum(1 for c in t if "\u4e00" <= c <= "\u9fff" or c == "々")
    alnum = sum(1 for c in t if (c.isascii() and c.isalnum()) or "０" <= c <= "ｚ")
    pause = sum(1 for c in t if c in "、，,") + len(re.findall(r"[。．！？!?…]+(?=.)", t))
    return PER_KANA * kana + PER_KANJI * kanji + PER_ALNUM * alnum + PER_PAUSE * pause + PER_LINE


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
    ap.add_argument("--voicevox", action="store_true", help="セリフの長さを VOICEVOX の audio_query で出す（参考用）")
    args = ap.parse_args()
    ep = args.episode or (mv.ROOT / "logs" / "current-episode").read_text().strip()

    events = [json.loads(l) for l in (mv.ROOT / "logs" / ep / "timeline.jsonl").read_text().splitlines()]
    frames = sorted((int(p.stem), p) for p in (mv.FRAMES / ep).glob("*.[pj][np]g"))
    says = [ev for ev in events if ev["event"] == "say"]
    idle = mv.idle_spans(events)

    voice, how = [text_seconds(s["text"]) for s in says], "文字列から"
    if args.voicevox:
        try:
            voice, how = [voice_seconds(s["text"]) for s in says], "VOICEVOX の audio_query で"
        except (urllib.error.URLError, OSError):
            how = "文字列から（VOICEVOX に届かない）"
    talk = sum(voice) + TAIL * len(says)

    # make_video の既定（live）では、話している間もその後の操作を流すので、場面の長さは重ならない分だけ延びる
    action = 0.0
    for i, sc in enumerate(says):
        end = says[i + 1]["tick"] if i + 1 < len(says) else (frames[-1][0] if frames else sc["tick"])
        moving = [f for f in frames if sc["tick"] < f[0] <= end]
        if len(moving) >= 2:
            spans = [s for s in idle if s[1] > sc["tick"] and s[0] < end]
            act = sum(mv.frame_durations(moving, spans)[0])
            narr = voice[i] + TAIL
            action += act if sc.get("frame") else max(0.0, act - narr)

    print(f"{ep}: 今の見込み {mmss(talk + action)}（セリフ {mmss(talk)}＋セリフに重ならない操作 {mmss(action)}）")
    print(f"  say {len(says)} 個・{sum(len(s['text']) for s in says)} 文字、セリフの長さは{how}見積もった")


if __name__ == "__main__":
    main()
