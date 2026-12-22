"""セリフの長さの見積もりと、セリフのどこから操作の絵を流し始めるか。

操作はセリフの後に行われるので、話し始めと同時に絵を流すと「〜するよ」と言い終える前に終わった絵になる。
"""
import array
import re
import wave

import yomi

# 第1〜3話のセリフ 164 本の音声の長さ（話速 1.15）に最小二乗で合わせた秒数。
# 漢字は読みの長さが分からないので平均で持つ。セリフが増えたら scratch で回帰し直してよい。
PER_KANA = 0.088  # かな 1 字（拗音の小書きは前の字と 1 拍なので数えない。っ・ん・ー は数える）
PER_KANJI = 0.164
PER_ALNUM = 0.164  # 読み辞書で置き換わらずに残った英数字
PER_PAUSE = 0.523  # 、と文中の。！？…（文末の分は無音にならない）
PER_LINE = 0.448
SMALL_KANA = set("ゃゅょぁぃぅぇぉゎャュョァィゥェォヮ")

SENTENCE_END = re.compile(r"[。！？!?]+[」』）]*")
SILENCE_MIN = 0.15  # これより長い無音を、読点・句点の間とみなす
SNAP = 1.5  # 見積もった切れ目から、この秒数以内の無音に合わせる


def text_seconds(text):
    """VOICEVOX を呼ばずに、セリフの文字列から音声の秒数を見積もる。"""
    t = yomi.apply(text)
    kana = sum(1 for c in t if "\u3041" <= c <= "\u30ff" and c not in SMALL_KANA and c != "・")
    kanji = sum(1 for c in t if "\u4e00" <= c <= "\u9fff" or c == "々")
    alnum = sum(1 for c in t if (c.isascii() and c.isalnum()) or "０" <= c <= "ｚ")
    pause = sum(1 for c in t if c in "、，,") + len(re.findall(r"[。．！？!?…]+(?=.)", t))
    return PER_KANA * kana + PER_KANJI * kanji + PER_ALNUM * alnum + PER_PAUSE * pause + PER_LINE


def split(text):
    """操作が始まる所でセリフを分ける。(前, 後, 印で指定されたか) を返す。印がなければ最初の文の後で分ける。"""
    mark = yomi.MARK.search(text)
    if mark:
        return text[:mark.start()], text[mark.end():], True
    end = SENTENCE_END.search(text)
    if end and text[end.end():].strip():
        return text[:end.end()], text[end.end():], False
    return "", text, False


def silences(wav):
    """音声の途中の無音の (開始秒, 終了秒) の列。頭と末尾の無音は除く。"""
    with wave.open(str(wav)) as w:
        rate = w.getframerate()
        samples = array.array("h", w.readframes(w.getnframes()))
    step = rate // 100
    level = [max(map(abs, samples[i:i + step])) for i in range(0, len(samples), step)]
    quiet = max(level, default=0) * 0.02
    spans, start = [], None
    for i, v in enumerate(level):
        if v <= quiet:
            start = i if start is None else start
        else:
            if start and (i - start) / 100 >= SILENCE_MIN:
                spans.append((start / 100, i / 100))
            start = None
    return spans


def head_seconds(text, voice, wav=None):
    """操作が始まる所までのセリフの秒数。wav があれば、近くの無音に合わせる。"""
    head, tail, _ = split(text)
    if not head.strip():
        return 0.0
    if not tail.strip():
        return voice
    whole = text_seconds(head + tail)
    at = voice * (text_seconds(head) - PER_LINE / 2) / whole
    near = [s for s, _ in silences(wav) if abs(s - at) <= SNAP] if wav else []
    return min(near, key=lambda s: abs(s - at)) if near else at


def schedule(head, marked, narr, act, speed):
    """(操作前の絵で止める秒数, 操作を遅くする倍率) を返す。

    act は早回しの操作の秒数。話の残りに合わせて遅くするが、実時間（speed 倍）より遅くはしない。
    それでも余る時は、印がなければ止める方を延ばし、話の終わりに操作の終わりを合わせる。
    """
    rest = narr - head
    if act <= 0 or act >= rest:
        return head, 1.0
    k = min(rest / act, speed)
    return (head if marked else narr - act * k), k
