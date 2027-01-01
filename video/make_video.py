"""logs/timeline.jsonl とカメラのスクショから、ナレーション・字幕つきの実況動画を作る。

場面は `act.py say` ごとに区切る。各場面は
  1. ナレーション部: 場面開始時点の静止画（実際にゲームを止めて考えていた時間）に字幕と音声を重ねる
  2. 操作部: 次の say までのスクショを SPEED 倍速でつなぐ
の順に並べる。

say の行に "who": "tsumugi" のように書くと、そのセリフだけ話し手（video/cast.py の CAST）が替わる。

使い方: python3 video/make_video.py --episode ep01 [--since-tick N] [--out out.mp4]

入力が前回と同じ場面は work/ の部品を使い回すので、セリフを直した後の書き出しは速い。
"""
import argparse
import array
import os
import hashlib
import inspect
import json
import random
import re
import struct
import subprocess
import time
import types
import wave
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from pathlib import Path

from cast import CAST, of as cast_of
import pace
import yomi

ROOT = Path(__file__).resolve().parent.parent
SHOT_ROOT = ROOT / "camera" / "write" / "script-output"
FRAMES = SHOT_ROOT / "frames"
TIMELINE = ROOT / "logs" / "timeline.jsonl"
# プレイ担当のセッション記録。worktree から起こしたセッションは worktree 名の置き場に入るので、全部の置き場から探す
TRANSCRIPTS = Path.home() / ".claude" / "projects"
TRANSCRIPT_DIRS = "-Users-nana-codes-auto-factorio*"
TEXTPNG = ROOT / "bin" / "textpng"
VOICEVOX = "http://127.0.0.1:50021"
W, H = 1280, 720
FPS = 30
SPEED = 4  # 操作部の早回し倍率。8 では歩く場面が速すぎて何をしているか追えなかった
TOUR_SPEED = 2  # 工場ツアー（tourNN）は、設備を見せるので遅くする
RIDE_WAIT_MIN_TICKS = 300
IDLE_MIN_TICKS = 300  # これより長い wait は棒立ちなので縮める
RIDE_WAIT = re.compile(r"\[boarded (\d+), left (\d+)\]")  # bot.lua の ride の結果
LANDING = re.compile(r"\[landing (\d+)-(\d+)\]")
IDLE_SECONDS = 1.0  # 縮めた棒立ちの動画上の長さ
CUT_SECONDS = 5.0  # act.py cut の区間を早送りで見せる長さ


def set_cast(who):
    """話し手の声・クレジット・立ち絵を決める。"""
    global SPEAKER, CREDIT, TACHIE, TACHIE_W, SUB_CX
    SPEAKER, CREDIT = CAST[who]["voice"], CAST[who]["credit"]
    TACHIE = ROOT / "assets" / who / "frames"
    TACHIE_W = struct.unpack(">I", (TACHIE / "eye-open_mouth-open.png").read_bytes()[16:20])[0]
    SUB_CX = (W - TACHIE_W) / 2  # 字幕は立ち絵を避けて左寄せ


set_cast("tsumugi")


def run(*cmd):
    subprocess.run(cmd, check=True, capture_output=True)


def parse_time(s):
    return datetime.fromisoformat(s.replace("Z", "+00:00"))


def read_again(path, tries=5):
    """iCloud に追い出されたファイルは、最初の読み込みが失敗し、少し待つと読める"""
    for left in reversed(range(tries)):
        try:
            return path.read_text()
        except OSError:
            if not left:
                raise
            time.sleep(3)


def token_curve():
    """セッション記録から (時刻, 累計トークン, 累計出力トークン) の列を作る。"""
    points = {}
    # local/play.py で遊んだ話は、話ごとの記録がある
    local = TIMELINE.with_name("usage.jsonl")
    if local.exists():
        curve, total, out = [], 0, 0
        for d in map(json.loads, local.read_text().splitlines()):
            total += d["input"] + d["output"]
            out += d["output"]
            curve.append((parse_time(d["at"]), total, out))
        return curve
    begin = parse_time(json.loads(TIMELINE.open().readline())["at"]).timestamp()
    says = [e["text"] for e in map(json.loads, TIMELINE.read_text().splitlines()) if e.get("event") == "say" and len(e["text"]) >= 15]
    for path in TRANSCRIPTS.glob(f"{TRANSCRIPT_DIRS}/*.jsonl"):
        try:
            # 前の話の記録は、始まりの数を引くので結果に出ない。iCloud に追い出されていると、読むだけで何分も止まる
            if path.stat().st_mtime < begin:
                continue
            text = read_again(path)
        except OSError as e:
            print(f"注意: セッション記録が読めず、トークンの数に入っていない: {path.name}（{e}）")
            continue
        # 司令塔や、並行して撮る別の話のセッションも同じ置き場にある。この話のセリフを打ったセッションだけ数える
        if not any('"tool_use"' in line and any(x in line for x in says) for line in text.splitlines()):
            continue
        for line in text.splitlines():
            try:
                d = json.loads(line)
            except json.JSONDecodeError:
                continue
            m = d.get("message")
            if not (isinstance(m, dict) and m.get("usage") and d.get("timestamp")):
                continue
            u = m["usage"]
            total = sum(u.get(k, 0) or 0 for k in
                        ("input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens", "output_tokens"))
            # 1 回の返事が中身ごとに何行にも分かれ、どの行にも同じ usage が付く
            points.setdefault(m.get("id") or d.get("uuid"), (parse_time(d["timestamp"]), total, u.get("output_tokens", 0) or 0))
    curve, acc_total, acc_out = [], 0, 0
    for t, total, out in sorted(points.values()):
        acc_total += total
        acc_out += out
        curve.append((t, acc_total, acc_out))
    return curve


def tokens_at(curve, when):
    total = out = 0
    for t, ct, co in curve:
        if t > when:
            break
        total, out = ct, co
    return total, out


def human(n):
    if n >= 1_000_000:
        return f"{n / 1_000_000:.1f}M"
    if n >= 1_000:
        return f"{n / 1_000:.0f}k"
    return str(n)


def overlay_png(path, play_tick, tokens, goal, subtitle=None):
    total, out = tokens
    s = play_tick // 60
    items = [
        {"text": f"プレイ時間 {s // 60:02d}:{s % 60:02d}\nトークン {human(total)}（出力 {human(out)}）",
         "x": W - 12, "y": 12, "size": 20, "bg": [0, 0, 0, 0.55], "anchor": "top-right"},
        {"text": CREDIT, "x": 12, "y": H - 30, "size": 14, "color": [1, 1, 1, 0.8], "bg": [0, 0, 0, 0.35]},
    ]
    if goal:
        items.append({"text": f"目標: {goal}", "x": W - 12, "y": 100, "size": 18, "bg": [0, 0, 0, 0.55], "anchor": "top-right"})
    if subtitle:
        items.append({"text": subtitle, "x": SUB_CX, "y": H - 40, "size": 30, "bg": [0.1, 0.05, 0.15, 0.75],
                      "anchor": "bottom-center", "maxWidth": 800})
    subprocess.run([str(TEXTPNG), str(path), str(W), str(H)], input=json.dumps(items).encode(), check=True)


def tts(text, path):
    text = yomi.apply(text)  # 読み間違いの置き換え（字幕は元の表記のまま）
    q = urllib.request.urlopen(urllib.request.Request(
        f"{VOICEVOX}/audio_query?" + urllib.parse.urlencode({"text": text, "speaker": SPEAKER}), method="POST"), timeout=120)
    query = json.load(q)
    query["speedScale"] = 1.15
    req = urllib.request.Request(f"{VOICEVOX}/synthesis?speaker={SPEAKER}", data=json.dumps(query).encode(),
                                 headers={"Content-Type": "application/json"}, method="POST")
    path.write_bytes(urllib.request.urlopen(req, timeout=120).read())


def duration(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(path)],
                         capture_output=True, text=True, check=True).stdout
    return float(out)


def mouth_levels(wav, frames):
    """音声の音量から、映像 1 コマごとの口の開き（closed / half / open）を決める。"""
    if wav is None:
        return ["closed"] * frames
    with wave.open(str(wav)) as w:
        rate, n = w.getframerate(), w.getnframes()
        samples = array.array("h", w.readframes(n))
    per = rate / FPS
    rms = []
    for i in range(frames):
        chunk = samples[int(i * per):int((i + 1) * per)]
        rms.append((sum(x * x for x in chunk) / len(chunk)) ** 0.5 if chunk else 0.0)
    peak = max(rms) or 1.0
    return ["closed" if r / peak < 0.12 else "half" if r / peak < 0.45 else "open" for r in rms]


def tachie_list(path, dur, wav=None, seed=0):
    """立ち絵の差分を 1 コマずつ並べた concat 用リストを書く（口パク・瞬きつき）。"""
    frames = max(1, int(dur * FPS) + 1)
    mouths = mouth_levels(wav, frames)
    rnd = random.Random(seed)
    next_blink, lines = rnd.uniform(1.0, 4.0), []
    for i, m in enumerate(mouths):
        t = i / FPS
        eye = "closed" if next_blink <= t < next_blink + 0.12 else "open"
        if t >= next_blink + 0.12:
            next_blink = t + rnd.uniform(2.5, 5.0)
        lines += [f"file '{TACHIE / f'eye-{eye}_mouth-{m}.png'}'", f"duration {1 / FPS:.5f}"]
    lines.append(lines[-2])
    path.write_text("\n".join(lines) + "\n")
    return path


ENCODE = ["-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p", "-r", str(FPS),
          "-c:a", "aac", "-ar", "48000", "-ac", "2"]


def narration_clip(frame, overlay, wav, out, seed):
    dur = duration(wav) + 0.4
    tl = tachie_list(out.with_suffix(".tachie.txt"), dur, wav, seed)
    run("ffmpeg", "-nostdin", "-y", "-loop", "1", "-i", str(frame), "-i", str(overlay), "-i", str(wav),
        "-f", "concat", "-safe", "0", "-i", str(tl),
        "-filter_complex", f"[0]scale={W}:{H}[g];[g][3]overlay=W-w-4:H-h[t];[t][1]overlay[v];[2]apad[a]",
        "-map", "[v]", "-map", "[a]", "-t", f"{dur:.3f}", *ENCODE, str(out))


def shrink(ticks):
    return min(IDLE_SECONDS, ticks / 60 / SPEED)


def until_end(events):
    """act.py cut <tick> end で決めた終わりより前の記録と、その tick を返す"""
    last = min((ev["tick"] for ev in events if ev["event"] == "end"), default=float("inf"))
    return [ev for ev in events if ev.get("tick", 0) < last], last


def idle_spans(events):
    """長さを変える tick の区間を (from, to, 動画上の秒数, 表示ラベル) で返す。

    操作の頭と末尾に積んだ長い wait は棒立ちなので IDLE_SECONDS に縮める。荷物が星へ降りる所は等速で見せる。
    """
    # 消した区間の前後のコマは続けて見せる。コマは 8 tick おきなので、両端に 1 コマ分の余裕を取る
    spans = [(ev["from"] - 8, ev["to"] + 8, 1 / 30, None) for ev in events if ev["event"] == "hide"]
    done = {}
    for i, ev in enumerate(events):
        if ev["event"] == "do":
            done[i] = next((e["tick"] for e in events[i + 1:] if e["event"] == "done"), None)
    for i, ev in enumerate(events):
        if ev["event"] != "do" or not isinstance(ev.get("tasks"), list):
            continue
        tasks = ev["tasks"]
        waits = [t.get("type") == "wait" for t in tasks]
        head = sum(t.get("ticks", 0) for t in tasks[:waits.index(False) if False in waits else len(tasks)])
        if head >= IDLE_MIN_TICKS:
            spans.append((ev["tick"], ev["tick"] + head, shrink(head), None))
        if all(waits) or not done.get(i):
            continue
        last = len(tasks) - waits[::-1].index(False)
        tail = sum(t.get("ticks", 0) for t in tasks[last:])
        if tail >= IDLE_MIN_TICKS:
            spans.append((done[i] - tail, done[i], shrink(tail), None))
    # 列車の発車を待った間
    for ev in events:
        for f in ev.get("finished") or []:
            if (m := RIDE_WAIT.search(f.get("msg") or "")) and int(m[2]) - int(m[1]) >= RIDE_WAIT_MIN_TICKS:
                spans.append((int(m[1]), int(m[2]), shrink(int(m[2]) - int(m[1])), None))
            if m := LANDING.search(f.get("msg") or ""):
                a, b = int(m[1]), int(m[2])
                spans.append((a, b, (b - a) / 60, None))
    # 手で指定した区間（道具が固まった間など）: {"event": "cut", "from": tick, "to": tick}
    # 何が起きたか見えるよう、消さずに早送りで見せる。
    # 重なった区間は 1 つにまとめる。別々のままだと、早送りが 2 回流れる
    cuts = []
    for a, b in sorted((ev["from"], ev["to"]) for ev in events if ev["event"] == "cut"):
        if cuts and a < cuts[-1][1]:
            cuts[-1][1] = max(b, cuts[-1][1])
        else:
            cuts.append([a, b])
    for a, b in cuts:
        m = (b - a) // 3600
        inside = f"{m // 60}時間{m % 60:02d}分" if m >= 60 else f"{m}分" if m else f"{(b - a) // 60}秒"
        label = f"早送り（ゲーム内 {inside}）"
        spans.append((a, b, CUT_SECONDS, label))
    return spans


def hurried_landings(events):
    """早送りの中で荷物が降りた tick の区間。縮めると、星の絵が一瞬だけ混じる"""
    cuts = [(ev["from"], ev["to"]) for ev in events if ev["event"] == "cut"]
    spans = [(int(m[1]), int(m[2])) for ev in events for f in ev.get("finished") or []
             if (m := LANDING.search(f.get("msg") or ""))]
    return [(a, b) for a, b in spans if any(c <= a < d for c, d in cuts)]


def shown_frames(frames, events):
    """act.py retake と cut --hide で消した区間を除いたコマ"""
    hidden = [(ev["from"], ev["to"]) for ev in events if ev["event"] == "hide"]
    return [f for f in frames if not any(a < f[0] <= b for a, b in hidden)]


def surface_switches(events):
    """セリフごとに、次のセリフまでの間で地上と宇宙が入れ替わる最初の tick（入れ替わらなければ None）"""
    out, on = [], None
    for ev in events:
        if ev["event"] == "say":
            if out and out[-1] is None and (ev.get("on") or None) != on:
                out[-1] = ev["tick"]
            on = ev.get("on") or None
            out.append(None)
        elif ev["event"] == "do" and out and out[-1] is None and (ev.get("on") or None) != on:
            out[-1] = ev["tick"]
    return out


def action_starts(events):
    """セリフごとに、その後の最初の do の tick（なければ None）"""
    out = []
    for ev in events:
        if ev["event"] == "say":
            out.append(None)
        elif ev["event"] == "do" and out and out[-1] is None:
            out[-1] = ev["tick"]
    return out


def moving_frames(frames, scenes, i, end, switches, starts):
    """場面のセリフから次のセリフまでのコマ。地上と宇宙が切り替わる所のコマは、切り替わった後の絵なので使わない"""
    # 映す所を移したセリフから do までのコマは、移る前の所を映している
    begin = starts[i] if scenes[i].get("live") and starts[i] else scenes[i]["tick"]
    until = switches[i]
    if until is None and i + 1 < len(scenes) and scenes[i + 1].get("live"):
        until = end
    return [f for f in frames if begin < f[0] and (f[0] <= end if until is None else f[0] < until)]


def is_tour(episode):
    return episode.startswith("tour")


def set_mode(episode):
    """話の種類に合わせて話し手と早回しを決める。ツアーの wait は設備を見せるための物なので縮めない。"""
    global SPEED, IDLE_MIN_TICKS
    set_cast(cast_of(episode))
    if is_tour(episode):
        SPEED, IDLE_MIN_TICKS = TOUR_SPEED, float("inf")


def frame_durations(frames, idle):
    """各コマの表示秒数と、ラベルを出す (開始秒, 終了秒, ラベル) の列。

    縮める区間は、区間全体がその区間の指定秒数になるよう縮める。
    """
    durs, labels = [], {}
    t = 0.0
    # 早送りの区間はカメラが撮れていない間もあるので、tick ではなくコマ数で等分する。
    count = {(a, b): sum(a <= f[0] < b for f in frames) for a, b, _, label in idle if label}
    for (tick, _), nxt in zip(frames, frames[1:] + [None]):
        end = nxt[0] if nxt else tick + 12
        dt = (end - tick) / 60 / SPEED
        for a, b, secs, label in idle:
            if label and a <= tick < b:
                dt = min(dt, secs / count[(a, b)])
            elif a <= tick and end <= b:
                dt *= secs / ((b - a) / 60 / SPEED)
            else:
                continue
            if label:
                s, _, _ = labels.get((a, b), (t, 0, label))
                labels[(a, b)] = (s, t + dt, label)
            break
        durs.append(dt)
        t += dt
    return durs, list(labels.values())


def action_clip(frames, overlay, out, work, seed, idle=()):
    lst = work / (out.stem + ".txt")
    lines = []
    durs, labels = frame_durations(frames, idle)
    for (tick, path), dt in zip(frames, durs):
        lines += [f"file '{path}'", f"duration {dt:.4f}"]
    lines.append(f"file '{frames[-1][1]}'")
    lst.write_text("\n".join(lines) + "\n")
    total = sum(durs)
    tl = tachie_list(out.with_suffix(".tachie.txt"), total, None, seed)
    inputs, graph, last = [], "", "v0"
    for k, (s, e, label) in enumerate(labels):
        png = work / f"{out.stem}_ff{k}.png"
        subprocess.run([str(TEXTPNG), str(png), str(W), str(H)], check=True, input=json.dumps(
            [{"text": f"▶▶ {label}", "x": 16, "y": 16, "size": 32, "bg": [0, 0, 0, 0.6]}]).encode())
        inputs += ["-i", str(png)]
        graph += f";[{last}][{4 + k}]overlay=enable='between(t,{s:.3f},{e:.3f})'[v{k + 1}]"
        last = f"v{k + 1}"
    run("ffmpeg", "-nostdin", "-y", "-f", "concat", "-safe", "0", "-i", str(lst), "-i", str(overlay),
        "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo", "-f", "concat", "-safe", "0", "-i", str(tl), *inputs,
        "-filter_complex", f"[0]scale={W}:{H},fps={FPS}[b];[b][3]overlay=W-w-4:H-h[t];[t][1]overlay[v0]" + graph,
        "-map", f"[{last}]", "-map", "2:a",
        "-t", f"{max(total, 1 / FPS):.3f}", *ENCODE, str(out))


def live_clip(still, frames, head, marked, ov_say, ov_act, wav, out, work, seed, idle=()):
    """head 秒までは操作前の絵 still で話し、そこから操作のコマを流す（既定。--still で静止画）。"""
    narr = duration(wav) + 0.4
    durs, labels = frame_durations(frames, idle)
    hold, k = pace.schedule(head, marked, narr, sum(durs), SPEED)
    durs = [d * k for d in durs]
    labels = [(hold + a * k, hold + b * k, label) for a, b, label in labels]
    if hold >= 1 / FPS:
        frames, durs = [still, *frames], [hold, *durs]
    total = sum(durs)
    dur = max(narr, total)
    lst = work / (out.stem + ".txt")
    lines = []
    for (tick, path), dt in zip(frames, durs):
        lines += [f"file '{path}'", f"duration {dt:.4f}"]
    lines += [f"file '{frames[-1][1]}'", f"duration {max(dur - total, 1 / FPS):.4f}", f"file '{frames[-1][1]}'"]
    lst.write_text("\n".join(lines) + "\n")
    tl = tachie_list(out.with_suffix(".tachie.txt"), dur, wav, seed)
    inputs, graph, last = [], "", "v0"
    for k, (a, b, label) in enumerate(labels):
        png = work / f"{out.stem}_ff{k}.png"
        subprocess.run([str(TEXTPNG), str(png), str(W), str(H)], check=True, input=json.dumps(
            [{"text": f"▶▶ {label}", "x": 16, "y": 16, "size": 32, "bg": [0, 0, 0, 0.6]}]).encode())
        inputs += ["-i", str(png)]
        graph += f";[{last}][{5 + k}]overlay=enable='between(t,{a:.3f},{b:.3f})'[v{k + 1}]"
        last = f"v{k + 1}"
    # 字幕つきの重ね絵はセリフの間だけ、その後は字幕なし
    run("ffmpeg", "-nostdin", "-y", "-f", "concat", "-safe", "0", "-i", str(lst), "-i", str(ov_say), "-i", str(wav),
        "-f", "concat", "-safe", "0", "-i", str(tl), "-i", str(ov_act), *inputs,
        "-filter_complex", f"[0]scale={W}:{H},fps={FPS}[b];[b][3]overlay=W-w-4:H-h[t];"
                           f"[t][1]overlay=enable='lt(t,{narr:.3f})'[u];[u][4]overlay=enable='gte(t,{narr:.3f})'[v0]"
                           + graph + ";[2]apad[a]",
        "-map", f"[{last}]", "-map", "[a]", "-t", f"{dur:.3f}", *ENCODE, str(out))


ADOPT = False  # --adopt: 鍵のない既存の部品を今の入力で作ったものとみなす

_file_digests = {}
_code_fingerprints = {}


def file_digest(path):
    path = Path(path)
    st = path.stat()
    k = (str(path), st.st_size, st.st_mtime_ns)
    if k not in _file_digests:
        _file_digests[k] = hashlib.sha256(path.read_bytes()).hexdigest()
    return _file_digests[k]


def _global_fingerprint(obj):
    """build から辿ったグローバル名の中身。描画結果に効くものだけ鍵になるよう、種類ごとに表し方を変える。"""
    if isinstance(obj, types.ModuleType):
        f = getattr(obj, "__file__", None)
        # このリポジトリのモジュール（yomi など）は中身ごと。標準ライブラリは名前だけ。
        return file_digest(f) if f and Path(f).resolve().is_relative_to(ROOT) else obj.__name__
    if isinstance(obj, Path):
        # 文字描画ツールや立ち絵は、置き場所でなく中身が出来上がりを決める
        if obj.is_file():
            return file_digest(obj)
        if obj.is_dir():
            return sorted((p.name, p.stat().st_size, p.stat().st_mtime_ns) for p in obj.iterdir() if p.is_file())
        return str(obj)
    if callable(obj) and not isinstance(obj, type):
        f = inspect.getsourcefile(obj) if inspect.isfunction(obj) else None
        if f and Path(f).resolve().is_relative_to(ROOT):
            return inspect.getsource(obj)
        return f"{getattr(obj, '__module__', '')}.{getattr(obj, '__qualname__', repr(obj))}"
    # 数値・文字列・リストなどの定数。repr にアドレスが入る物は毎回変わるが、それは作り直しすぎの側に倒れる。
    return obj if isinstance(obj, (int, float, str, bool, list, tuple, dict, type(None))) else repr(obj)


def code_fingerprint(build):
    """build（部品を作る lambda）が呼ぶこのファイルの関数を辿り、ソースと参照する定数・ファイルをまとめる。

    部品の種類ごとに、出来上がりに効くコードだけが鍵に入る。操作部だけが使う関数を直しても、
    TTS やナレーション部は作り直さない。辿り方は名前の参照なので、関係ないものまで拾うことはあっても
    （例: subprocess.run の run）、関数の中から使っているものを落とすことはない。
    """
    code = build.__code__
    if code in _code_fingerprints:
        return _code_fingerprints[code]
    g = build.__globals__

    def names(c):
        yield from c.co_names
        for k in c.co_consts:
            if isinstance(k, types.CodeType):
                yield from names(k)

    parts, todo = {"<build>": inspect.getsource(build)}, list(names(code))
    while todo:
        name = todo.pop()
        if name in parts or name not in g:
            continue
        obj = g[name]
        parts[name] = _global_fingerprint(obj)
        if inspect.isfunction(obj) and obj.__globals__ is g:
            todo += names(obj.__code__)
    fp = hashlib.sha256(json.dumps(sorted(parts.items()), ensure_ascii=False, default=str).encode()).hexdigest()
    _code_fingerprints[code] = fp
    return fp


def cached(out, key, build, inputs=(), jobs=None):
    """鍵が前回と同じで out が残っていれば build を飛ばす。

    鍵は key・build が辿るコードと定数（code_fingerprint）・build が閉じ込めた変数の値・inputs の中身からなる。
    閉じ込めた変数を全部入れるので、key に書き忘れた入力があっても古い部品は使われない。
    inputs には、前段で作り直されうる部品（wav など）を渡す。中身が変われば作り直す。
    jobs に list を渡すと、作り直しをその場でせず list に積む（後でまとめて並列に作る）。
    """
    keyfile = out.with_name(out.name + ".key")
    closure = [c.cell_contents for c in build.__closure__ or ()]
    digest = hashlib.sha256(json.dumps(
        [key, code_fingerprint(build), closure, [file_digest(p) for p in inputs]],
        ensure_ascii=False, default=str).encode()).hexdigest()
    if out.exists() and ((keyfile.exists() and keyfile.read_text() == digest) or (ADOPT and not keyfile.exists())):
        keyfile.write_text(digest)
        return False

    def job():
        build()
        keyfile.write_text(digest)
    if jobs is None:
        job()
    else:
        jobs.append(job)
    return True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--since-tick", type=int, default=0)
    ap.add_argument("--episode", default="", help="ep01 等。指定すると logs/<ep>/ と frames/<ep>/ を使う")
    ap.add_argument("--out", default=None)
    ap.add_argument("--adopt", action="store_true", help="鍵のない既存の部品を作り直さずに使う")
    ap.add_argument("--still", dest="live", action="store_false",
                    help="話している間は静止画にする（第 12 話までの形）。既定は、話している間もその後の操作のコマを流す")
    ap.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 2) // 2), help="部品を同時に作る数")
    args = ap.parse_args()
    global FRAMES, TIMELINE, ADOPT
    set_mode(args.episode)
    ADOPT = args.adopt
    if args.episode:
        FRAMES = FRAMES / args.episode
        TIMELINE = ROOT / "logs" / args.episode / "timeline.jsonl"
    if args.out is None:
        args.out = str(ROOT / "video" / "out" / (args.episode or "trial") / "episode.mp4")

    events = [json.loads(l) for l in TIMELINE.read_text().splitlines()]
    # ディスクが満杯の間は 0 バイトの画像ができる。読むと書き出しが壊れるので飛ばす（第 24 話）
    empty = [p for p in FRAMES.glob("*.[pj][np]g") if p.stat().st_size == 0]
    events, last = until_end(events)
    if empty:
        print(f"0 バイトの画像 {len(empty)} 枚を飛ばす（ディスクが満杯だった間の物）")
    frames = sorted((int(p.stem), p) for p in FRAMES.glob("*.[pj][np]g") if p.stat().st_size > 0 and int(p.stem) < last)
    hidden = hurried_landings(events)
    frames = [f for f in frames if not any(a <= f[0] <= b for a, b in hidden)]
    curve = token_curve()
    out = Path(args.out).resolve()  # 部品の鍵に場所が入るので、相対・絶対の書き方で作り直しにならないようそろえる
    work = out.parent / "work"
    work.mkdir(parents=True, exist_ok=True)

    goal = ""
    scenes = []
    for ev in events:
        # ツアーでは、場所の名前を画面のパネルに出している
        if ev["event"] == "goal" and not is_tour(args.episode):
            goal = ev["goal"]
        if ev["event"] == "say" and ev["tick"] >= args.since_tick:
            # text は字幕（読みの指定を外す）、raw は読み上げの元
            scenes.append({"tick": ev["tick"], "text": yomi.display(ev["text"]), "raw": ev["text"],
                           "at": parse_time(ev["at"]), "goal": goal, "frame": ev.get("frame"), "live": ev.get("live", False),
                           "replay": ev.get("replay"),
                           "who": ev.get("who") or cast_of(args.episode)})

    idle = idle_spans(events)
    visible = shown_frames(frames, events)
    shown = [ev for ev in events if ev["event"] != "say" or ev["tick"] >= args.since_tick]
    switches, starts = surface_switches(shown), action_starts(shown)
    first_at = parse_time(events[0]["at"]) if args.episode and events else (scenes[0]["at"] if scenes else None)
    base = tokens_at(curve, first_at) if first_at else (0, 0)
    clips = []
    rebuilt = {"tts": 0, "say": 0, "act": 0}
    jobs = []

    # 部品の作り直しは後で並列に走らせるので、lambda が掴む変数を場面ごとの関数の中に閉じ込める。
    def scene(i, sc):
        end = scenes[i + 1]["tick"] if i + 1 < len(scenes) else (frames[-1][0] if frames else sc["tick"])
        still = next((f for f in reversed(frames) if f[0] <= sc["tick"]), frames[0])
        # act.py say --at で撮った、話している場所の絵
        if sc["frame"] and (SHOT_ROOT / sc["frame"]).exists():
            still = (sc["tick"], SHOT_ROOT / sc["frame"])
        # その回で使った分（回の最初のイベント時点からの増加）
        now_total, now_out = tokens_at(curve, sc["at"])
        tokens = (now_total - base[0], now_out - base[1])

        # 字幕の部品が鍵に wav の中身を使うので、TTS はその場で作る
        wav = work / f"s{i:03d}.wav"
        spoken = yomi.apply(sc["raw"])
        rebuilt["tts"] += cached(wav, ["tts", spoken, SPEAKER], lambda: tts(sc["raw"], wav))
        moving = moving_frames(visible, scenes, i, end, switches, starts)
        spans = [s for s in idle if s[1] > sc["tick"] and s[0] < end]
        ov = work / f"s{i:03d}_say.png"
        # まとめで、前の場面（巣との戦いなど）のコマを、話す間だけ流し直す
        again = [f for f in visible if sc["replay"] and sc["replay"] <= f[0] <= sc["replay"] + (duration(wav) + 0.4) * 60 * SPEED]
        if len(again) >= 2:
            clip = work / f"s{i:03d}_again.mp4"
            rebuilt["say"] += cached(
                clip, ["again", spoken, sc["text"], sc["tick"], tokens, sc["goal"], [str(f[1]) for f in again], i],
                lambda: (overlay_png(ov, sc["tick"], tokens, sc["goal"], subtitle=sc["text"]),
                         live_clip(again[0], again, 0, True, ov, ov, wav, clip, work, seed=i * 2)),
                inputs=[wav], jobs=jobs)
            clips.append(clip)
        # --at で撮った絵は、話している場所が操作の場所と違うので静止画のまま
        elif args.live and len(moving) >= 2 and (sc["live"] or not sc["frame"]):
            ov2 = work / f"s{i:03d}_act.png"
            clip = work / f"s{i:03d}_live.mp4"
            head = pace.head_seconds(sc["raw"], duration(wav), wav)
            marked = pace.split(sc["raw"])[2]
            rebuilt["act"] += cached(
                clip, ["live", spoken, sc["text"], sc["tick"], end, tokens, sc["goal"], [str(f[1]) for f in moving], i, spans]
                + ([str(still[1])] if sc["frame"] else []),
                lambda: (overlay_png(ov, sc["tick"], tokens, sc["goal"], subtitle=sc["text"]),
                         overlay_png(ov2, sc["tick"], tokens, sc["goal"]),
                         live_clip(still, moving, head, marked, ov, ov2, wav, clip, work, seed=i * 2, idle=spans)),
                inputs=[wav], jobs=jobs)
            clips.append(clip)
            print(f"scene {i}: tick {sc['tick']}-{end}, {len(moving)} frames (live): {sc['text']}", flush=True)
            return
        else:
            clip = work / f"s{i:03d}_a.mp4"
            rebuilt["say"] += cached(clip, ["say", spoken, sc["text"], sc["tick"], tokens, sc["goal"], str(still[1]), i],
                                     lambda: (overlay_png(ov, sc["tick"], tokens, sc["goal"], subtitle=sc["text"]),
                                              narration_clip(still[1], ov, wav, clip, seed=i * 2)),
                                     inputs=[wav], jobs=jobs)
            clips.append(clip)

        if len(moving) >= 2:
            ov2 = work / f"s{i:03d}_act.png"
            clip2 = work / f"s{i:03d}_b.mp4"
            rebuilt["act"] += cached(
                clip2, ["act", sc["tick"], end, tokens, sc["goal"], [str(f[1]) for f in moving], i, spans],
                lambda: (overlay_png(ov2, sc["tick"], tokens, sc["goal"]),
                         action_clip(moving, ov2, clip2, work, seed=i * 2 + 1, idle=spans)),
                jobs=jobs)
            clips.append(clip2)
        print(f"scene {i}: tick {sc['tick']}-{end}, {len(moving)} frames: {sc['text']}", flush=True)

    def build_clips():
        print(f"building {len(jobs)} clips with {args.jobs} jobs", flush=True)
        with ThreadPoolExecutor(args.jobs) as pool:
            for f in [pool.submit(j) for j in jobs]:
                f.result()
        jobs.clear()

    who = cast_of(args.episode)
    for i, sc in enumerate(scenes):
        if sc["who"] != who:
            # 積んだ仕事も部品の鍵も話し手の大域変数を読むので、替える前に作り終える
            build_clips()
            who = sc["who"]
            set_cast(who)
            _code_fingerprints.clear()
        scene(i, sc)
    build_clips()

    lst = work / "clips.txt"
    lst.write_text("".join(f"file '{c}'\n" for c in clips))
    run("ffmpeg", "-nostdin", "-y", "-f", "concat", "-safe", "0", "-i", str(lst), "-c", "copy", str(part := out.with_name(f"{out.stem}.part{out.suffix}")))
    # 見ている途中の動画を壊さないよう、できてから入れ替える
    part.replace(out)
    n = rebuilt["say"] + rebuilt["act"]
    print(f"wrote {out} ({duration(out):.1f}s, {n}/{len(clips)} clips rebuilt;"
          f" tts {rebuilt['tts']}, say {rebuilt['say']}, act {rebuilt['act']})")


if __name__ == "__main__":
    main()
