"""話し手ごとの声・立ち絵・クレジット。話の名前で決まる（ossNN と qwenNN はずんだもん、ほかはつむぎ）。"""

# voice は VOICEVOX の speaker。立ち絵は PSD を video/psd_extract.py で assets/<dir>/parts に分け、video/tachie.py <dir> で frames を作る。
# size は PSD の大きさ、crop は胸から上（x, y, 幅, 高さ）。show は、PSD の表示のままにしない組の選び方
CAST = {
    "tsumugi": {"name": "つむぎ", "voice": 8, "credit": "VOICEVOX:春日部つむぎ", "size": (2037, 4084), "crop": (300, 80, 1400, 1450),
                "eyes": {"open": "*普通", "closed": "*綴じ"}, "mouths": {"closed": "*綴じ　にこ", "half": "*う", "open": "*あ"}, "show": {}},
    "zundamon": {"name": "ずんだもん", "voice": 3, "credit": "VOICEVOX:ずんだもん　立ち絵:坂本アヒル", "size": (1082, 1594), "crop": (130, 40, 830, 860),
                 "eyes": {"open": "*基本目", "closed": "*閉じ目"}, "mouths": {"closed": "*むふ", "half": "*お", "open": "*ほあー"},
                 "show": {"!眉": "*基本眉", "!左腕": "*基本", "!右腕": "*基本"}},
}


def of(episode):
    return "zundamon" if episode.startswith(("oss", "qwen")) else "tsumugi"
