"""VOICEVOX の読みを確認・修正する。

VOICEVOX の audio_query はアクセント句ごとのモーラ（カナ）を返すので、それを並べて
台本と見比べ、読み間違いを見つける。直し方は logs/yomi.json の置き換え辞書
（表記 → 読ませたい表記）に追加する。字幕は元の表記のまま、音声だけ置き換えた文で作る。

使い方:
  python3 video/yomi.py check [--episode ep01] [--since-tick N]   台本ごとに「元の文 / 読み上げ用の文 / 読み」を出す
  python3 video/yomi.py read '<文>'              1 文の読みを確認する
"""
import json
import re
import sys
import urllib.parse
import urllib.request
from pathlib import Path

from cast import CAST, of as cast_of

ROOT = Path(__file__).resolve().parent.parent
DICT = ROOT / "logs" / "yomi.json"
TIMELINE = ROOT / "logs" / "timeline.jsonl"
VOICEVOX = "http://127.0.0.1:50021"
SPEAKER = 8  # check は、話の話し手の声に替える


def load_dict():
    return json.loads(DICT.read_text()) if DICT.exists() else {}


# 読みの指定: 「入《はい》れた」のように、漢字の直後に《読み》を書くと、その漢字をその読みで読ませる。
# 同じ表記で読みが文脈で変わる物（入れる: いれる／はいれる）は置き換えの辞書で直せないので、書く側が決める。
RUBY = re.compile(r"([\u3005\u4e00-\u9fff]+)《([^》]+)》")


# 操作の絵を流し始める所の印。1 本に 1 つ、字幕にも読み上げにも出さない（pace.py）。
MARK = re.compile(r"[｜|]")


def display(text):
    """字幕に出す文にする。読みの指定《…》と操作の始まりの印を外す。"""
    return re.sub(rf"[ 　]*{MARK.pattern}[ 　]*", "", re.sub(r"《[^》]*》", "", text))


def ruby(mt):
    kanji, yomi = mt.groups()
    # 「三枚入《い》れて」を全部の漢字にかけると「三枚」が声から消えるので、「入」はその 1 字だけの読みにする
    head = kanji[:-1] if kanji.endswith("入") and yomi in ("い", "はい") else ""
    # ひらがなのまま渡すと前の助詞とつながって区切りを誤る（「中に・はいれる」が「中には・いれる」）ので、カタカナにする
    return head + "".join(chr(ord(ch) + 0x60) if "ぁ" <= ch <= "ゖ" else ch for ch in yomi)


def apply(text, d=None):
    """読み上げ用の文にする。読みの指定を先に当て、残りを長い表記から順に置き換える。"""
    text = MARK.sub("", text)
    text = RUBY.sub(ruby, text)
    # 数の後の「話」は「わ」。「22話かけて」を「ニジュウニ・ハナシカケテ」と読んだ（第 22 話）
    text = re.sub(r"([0-9０-９〇一二三四五六七八九十百])[ 　]*話", r"\1ワ", text)
    # 空白があると「イチ、ツ」「イチ、ワケ」と切れる
    text = re.sub(r"(?<=[0-9０-９])[ 　]+(?=[ぁ-んァ-ヶ一-龥])|(?<=[ぁ-んァ-ヶ一-龥])[ 　]+(?=[0-9０-９])", "", text)
    d = load_dict() if d is None else d
    for k in sorted(d, key=len, reverse=True):
        text = text.replace(k, d[k])
    # 時間の「二分・九分・十分」を「ニブン・クブ・ジュウブン」と読む。「十分の一」「十分に」などは時間ではない
    text = re.sub(r"(?<![二三四五六七八九十百])([二九])分(?![のさす割])", lambda mt: {"二": "2", "九": "9"}[mt.group(1)] + "分", text)
    text = re.sub(r"(?<![二三四五六七八九十百])十分(?=くらい|ぐらい|ちょっと|ほど|間|後|半|おき|前|たって|かか)", "10分", text)
    # 「五分の一」「八割五分」を「ゴフンノイチ」「ハチワリゴフン」と読む
    text = re.sub(r"([二三四五六七八九十百0-9])分(?=の[一二三四五六七八九十0-9])", r"\1ブン", text)
    text = re.sub(r"(割[一二三四五六七八九0-9])分", r"\1ブ", text)
    # 「角」を VOICEVOX は「かく」と読む。「方角」「三角」「角度」などの熟語は除く
    return re.sub(r"(?<![方三四多直内外街一])角(?![度形材])", "カド", text)


def query(text):
    req = urllib.request.Request(
        f"{VOICEVOX}/audio_query?" + urllib.parse.urlencode({"text": text, "speaker": SPEAKER}), method="POST")
    return json.load(urllib.request.urlopen(req))


def reading(q):
    phrases = []
    for ap in q["accent_phrases"]:
        s = "".join(m["text"] for m in ap["moras"])
        if ap.get("pause_mora"):
            s += "、"
        phrases.append(s)
    return "/".join(phrases)


def main():
    global SPEAKER
    cmd = sys.argv[1]
    if cmd == "read":
        t = apply(sys.argv[2])
        print(t)
        print(reading(query(t)))
        return
    since = int(sys.argv[sys.argv.index("--since-tick") + 1]) if "--since-tick" in sys.argv else 0
    timeline = TIMELINE
    if "--episode" in sys.argv:
        episode = sys.argv[sys.argv.index("--episode") + 1]
        timeline = ROOT / "logs" / episode / "timeline.jsonl"
        SPEAKER = CAST[cast_of(episode)]["voice"]
    d = load_dict()
    for line in timeline.read_text().splitlines():
        ev = json.loads(line)
        if ev.get("event") != "say" or ev["tick"] < since:
            continue
        t = apply(ev["text"], d)
        print(f'[{ev["tick"]}] {ev["text"]}')
        if t != ev["text"]:
            print(f"   読み上げ用: {t}")
        print(f"   読み: {reading(query(t))}")


if __name__ == "__main__":
    main()
