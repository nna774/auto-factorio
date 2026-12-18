"""つむぎ公式立ち絵の PSD から、指定したレイヤーを位置つきの RGBA PNG として書き出す。

外部ライブラリなしで読む最小実装。対応: 8bit RGB、通常合成、RAW / RLE 圧縮。
使い方: python3 video/psd_extract.py <psd> <outdir>
出力: <outdir>/<id>.png と <outdir>/layers.json（レイヤー名・フォルダ・表示状態・位置）
"""
import json
import struct
import sys
import zlib
from pathlib import Path


def read(f, fmt):
    return struct.unpack(">" + fmt, f.read(struct.calcsize(">" + fmt)))


def packbits(data, size):
    out = bytearray()
    i, n = 0, len(data)
    while i < n and len(out) < size:
        c = data[i]
        i += 1
        if c < 128:
            out += data[i:i + c + 1]
            i += c + 1
        elif c > 128:
            out += bytes([data[i]]) * (257 - c)
            i += 1
    return bytes(out[:size])


def decode_channel(raw, w, h):
    comp = struct.unpack(">H", raw[:2])[0]
    if comp == 0:
        return raw[2:2 + w * h]
    if comp != 1:
        raise ValueError(f"unsupported compression {comp}")
    counts = struct.unpack(f">{h}H", raw[2:2 + 2 * h])
    pos = 2 + 2 * h
    rows = []
    for c in counts:
        rows.append(packbits(raw[pos:pos + c], w))
        pos += c
    return b"".join(rows)


def write_png(path, w, h, rgba):
    stride = w * 4
    raw = b"".join(b"\x00" + rgba[y * stride:(y + 1) * stride] for y in range(h))

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)

    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))


def main():
    psd, outdir = Path(sys.argv[1]), Path(sys.argv[2])
    outdir.mkdir(parents=True, exist_ok=True)
    f = psd.open("rb")
    f.read(26)
    f.seek(read(f, "I")[0], 1)
    f.seek(read(f, "I")[0], 1)
    read(f, "I")
    read(f, "I")
    count = abs(read(f, "h")[0])
    layers = []
    for _ in range(count):
        top, left, bottom, right, nch = read(f, "iiiiH")
        chans = [read(f, "hI") for _ in range(nch)]
        f.read(8)
        opacity, clip, flags, _ = read(f, "BBBB")
        extra = read(f, "I")[0]
        end = f.tell() + extra
        mask_len = read(f, "I")[0]
        mask = f.read(mask_len)
        f.seek(read(f, "I")[0], 1)
        n = f.read(1)[0]
        name = f.read(n).decode("cp932", "replace")
        f.read((4 - (n + 1) % 4) % 4)
        divider = None
        while f.tell() < end:
            if f.read(4) not in (b"8BIM", b"8B64"):
                break
            key = f.read(4)
            ln = read(f, "I")[0]
            data = f.read(ln)
            if key == b"luni":
                l = struct.unpack(">I", data[:4])[0]
                name = data[4:4 + 2 * l].decode("utf-16-be")
            elif key == b"lsct":
                divider = struct.unpack(">I", data[:4])[0]
            if ln % 2:
                f.read(1)
        f.seek(end)
        mbox = struct.unpack(">iiii", mask[:16]) if mask_len >= 16 else None
        layers.append({"name": name, "divider": divider, "hidden": bool(flags & 2), "opacity": opacity,
                       "box": [left, top, right, bottom], "chans": chans, "mask_box": mbox})

    # チャンネル画像データ（レイヤー順・チャンネル順に並んでいる）
    for L in layers:
        L["raw"] = {cid: f.read(ln) for cid, ln in L["chans"]}

    # フォルダ構造（PSD は下→上の順。逆順にたどる）
    stack, out = [], []
    for i, L in enumerate(reversed(layers)):
        if L["divider"] == 3:
            stack.pop()
            continue
        if L["divider"] in (1, 2):
            stack.append((L["name"], L["hidden"]))
            continue
        left, top, right, bottom = L["box"]
        w, h = right - left, bottom - top
        if w <= 0 or h <= 0:
            continue
        ch = {cid: decode_channel(raw, w, h) for cid, raw in L["raw"].items() if cid in (-1, 0, 1, 2)}
        rgba = bytearray(w * h * 4)
        rgba[0::4], rgba[1::4], rgba[2::4] = ch[0], ch[1], ch[2]
        rgba[3::4] = ch.get(-1, b"\xff" * (w * h))
        lid = f"L{i:03d}"
        write_png(outdir / f"{lid}.png", w, h, bytes(rgba))
        path = "/".join(n for n, _ in stack)
        out.append({"id": lid, "name": L["name"], "path": path, "hidden": L["hidden"],
                    "folder_hidden": any(hd for _, hd in stack),
                    "x": left, "y": top, "w": w, "h": h})
        print(lid, path, L["name"], "hidden" if L["hidden"] else "")
    (outdir / "layers.json").write_text(json.dumps(out, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
