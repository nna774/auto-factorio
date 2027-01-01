"""書き出しをせずに、今の記録で動画を作ったら何分になるかを見積もる。

make_video.py と同じ場面割りで、
  - セリフ部: 読み置き換え後の文字列から音声の秒数を見積もり（pace.text_seconds）、0.4 秒（narration_clip の余白）を足す
  - 操作部: カメラのコマの間隔から make_video.frame_durations をそのまま使う
を足す。--voicevox を付けると、セリフ部を VOICEVOX の audio_query が返す音素の長さで出す（参考用）。

使い方: python3 video/estimate.py [epNN] [--voicevox]   （話数の省略時は logs/current-episode の話）
"""
import argparse
import json
import urllib.error
import urllib.parse
import urllib.request

import make_video as mv
import pace
import yomi

SPEED_SCALE = 1.15  # make_video.tts と同じ話速
TAIL = 0.4  # narration_clip が音声の後ろに足す秒数
STILL_MAX = 0.4
STILL_LONG = 10
SILENT_LONG = 15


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
    mv.set_mode(ep)

    events = [json.loads(l) for l in (mv.ROOT / "logs" / ep / "timeline.jsonl").read_text().splitlines()]
    events, last = mv.until_end(events)
    frames = sorted((int(p.stem), p) for p in (mv.FRAMES / ep).glob("*.[pj][np]g") if p.stat().st_size > 0 and int(p.stem) < last)
    says = [ev for ev in events if ev["event"] == "say"]
    idle = mv.idle_spans(events)
    visible = mv.shown_frames(frames, events)
    switches, starts = mv.surface_switches(events), mv.action_starts(events)

    voice, how = [pace.text_seconds(s["text"]) for s in says], "文字列から"
    if args.voicevox:
        try:
            voice, how = [voice_seconds(s["text"]) for s in says], "VOICEVOX の audio_query で"
        except (urllib.error.URLError, OSError):
            how = "文字列から（VOICEVOX に届かない）"
    talk = sum(voice) + TAIL * len(says)

    # make_video の既定（live）では、話の途中から操作を流すので、場面の長さは重ならない分だけ延びる
    action = 0.0
    stopped = []  # (絵が止まっている秒数, セリフの番号)
    silent = []  # (話の後に無言の操作が続く秒数, セリフの番号)
    for i, sc in enumerate(says):
        end = says[i + 1]["tick"] if i + 1 < len(says) else (frames[-1][0] if frames else sc["tick"])
        before = action
        moving = mv.moving_frames(visible, says, i, end, switches, starts)
        frozen = voice[i] + TAIL
        if sc.get("replay"):
            frozen = 0.0
        elif len(moving) >= 2:
            spans = [s for s in idle if s[1] > sc["tick"] and s[0] < end]
            act = sum(mv.frame_durations(moving, spans)[0])
            narr = voice[i] + TAIL
            if sc.get("frame") and not sc.get("live"):
                action += act
            else:
                hold, k = pace.schedule(pace.head_seconds(sc["text"], voice[i]), pace.split(sc["text"])[2], narr, act, mv.SPEED)
                action += max(0.0, hold + act * k - narr)
                frozen = hold + max(0.0, narr - hold - act * k)
        stopped.append((frozen, i))
        silent.append((action - before, i))

    print(f"{ep}: 今の見込み {mmss(talk + action)}（セリフ {mmss(talk)}＋セリフに重ならない操作 {mmss(action)}）")
    still = sum(s for s, _ in stopped)
    print(f"  絵が止まっている時間 {mmss(still)}（{still / max(talk + action, 1):.0%}。{STILL_MAX:.0%} 以下が目安）")
    over = still / max(talk + action, 1) > STILL_MAX
    long = [(s, i) for s, i in sorted(stopped, reverse=True) if over or s >= STILL_LONG]
    if long:
        print("  絵が止まる長さの上位（ここから縮める）:" if over else f"  {STILL_LONG} 秒以上止まるセリフ {len(long)} 本。長い順:")
        for s, i in long[:15]:
            print(f"    {s:.0f} 秒 [{says[i]['tick']}] {says[i]['text'][:30]}…")
    quiet = [(s, i) for s, i in sorted(silent, reverse=True) if s >= SILENT_LONG]
    if quiet:
        print(f"  話の後に {SILENT_LONG} 秒以上、無言の操作が続く所 {len(quiet)} か所。セリフを足すか、act.py cut <始め> <終わり> で早送りにする:")
        for s, i in quiet[:5]:
            end = says[i + 1]["tick"] if i + 1 < len(says) else frames[-1][0]
            print(f"    {s:.0f} 秒 [{says[i]['tick']}〜{end}] {says[i]['text'][:30]}…")
    print(f"  say {len(says)} 個・{sum(len(s['text']) for s in says)} 文字、セリフの長さは{how}見積もった")


if __name__ == "__main__":
    main()
