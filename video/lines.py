"""話のセリフ（タイムラインの say）を一覧・差し替え・追加・削除する。

  python3 video/lines.py ep01 list [検索語]
  python3 video/lines.py ep01 set <番号> '<新しいセリフ>'
  python3 video/lines.py ep01 replace '<元の文字列>' '<新しい文字列>'
  python3 video/lines.py ep01 insert <番号> '<セリフ>'   # その番号の場面の直前に足す
  python3 video/lines.py ep01 insert --tick <tick> '<セリフ>'   # 長い操作の途中に足す。その時の絵で話す
  python3 video/lines.py ep01 delete <番号>

番号は list の左端。直した後は make_video.py を流せば、変わった場面だけ作り直される。
insert / delete は後ろの場面の番号がずれるので、それ以降の場面も作り直しになる。
"""
import json
import sys
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def load(ep):
    path = ROOT / "logs" / ep / "timeline.jsonl"
    return path, [json.loads(l) for l in path.read_text().splitlines() if l.strip()]


def save(path, events):
    path.write_text("".join(json.dumps(e, ensure_ascii=False) + "\n" for e in events))


def say_indexes(events):
    return [i for i, e in enumerate(events) if e.get("event") == "say"]


def show(n, e):
    print(f"{n:3d}  tick {e['tick']:>6}  {e['text']}")


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    ep, cmd, args = sys.argv[1], sys.argv[2], sys.argv[3:]
    path, events = load(ep)
    says = say_indexes(events)

    if cmd == "list":
        for n, i in enumerate(says):
            if not args or args[0] in events[i]["text"]:
                show(n, events[i])
        return

    if cmd == "set":
        n, text = int(args[0]), args[1]
        events[says[n]]["text"] = text
        changed = [n]
    elif cmd == "replace":
        old, new = args
        hits = [n for n, i in enumerate(says) if old in events[i]["text"]]
        if len(hits) != 1:
            sys.exit(f"「{old}」を含むセリフが {len(hits)} 個ある。1 個に絞れる文字列にするか set を使え。")
        events[says[hits[0]]]["text"] = events[says[hits[0]]]["text"].replace(old, new)
        changed = hits
    elif cmd == "insert" and args[0] == "--tick":
        tick, text = int(args[1]), args[2]
        i = max((k for k, e in enumerate(events) if e.get("event") in ("do", "done", "say", "goal") and e.get("tick", 0) <= tick), default=None)
        if i is None or i + 1 == len(events):
            sys.exit(f"tick {tick} は記録の外")
        a, b = events[i], events[i + 1]
        ta, tb = (datetime.fromisoformat(e["at"]) for e in (a, b))
        part = min(1, max(0, (tick - a["tick"]) / max(1, b.get("tick", tick) - a["tick"])))
        on = next((e["on"] for e in reversed(events[:i + 1]) if "on" in e), "")
        events.insert(i + 1, {"tick": tick, "text": text, "on": on, "event": "say", "at": (ta + (tb - ta) * part).isoformat()})
        changed = [say_indexes(events).index(i + 1)]
    elif cmd == "insert":
        n, text = int(args[0]), args[1]
        # 挿入先の場面と同じ時刻・tick にして、その場面の静止画で喋らせる。
        new = dict(events[says[n]], text=text)
        events.insert(says[n], new)
        changed = [n]
    elif cmd == "delete":
        n = int(args[0])
        show(n, events[says[n]])
        del events[says[n]]
        save(path, events)
        print("を消した。")
        return
    else:
        sys.exit(__doc__)

    save(path, events)
    events = load(ep)[1]
    says = say_indexes(events)
    for n in changed:
        show(n, events[says[n]])


if __name__ == "__main__":
    main()
