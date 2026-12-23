#!/usr/bin/env python3
"""小さなローカルのモデル（Ollama）に 1 話遊ばせる。

文脈が 32k しかないので、やり取りは積まず、毎回「決まり・方針・いまの状態・メモ・直近の数手」だけを渡す。
操作と記録は bot/act.py にまかせるので、書き出しは普通の話と同じ道具でできる。

  python3 local/play.py oss32 --direction local/direction-32.md [--model gpt-oss-32k] [--minutes 14] [--calls 400]
  python3 local/play.py none --dry --calls 8 ...   ゲームなしで返事だけ試す
途中で止めても、同じコマンドで続きから始まる。
"""
import argparse
import json
import re
import subprocess
import sys
import time
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIRS = {"north", "east", "south", "west"}
SECTIONS = ["止まっている", "組立機", "かまど", "採掘機", "研究所", "箱", "発電", "敵", "見つけている資源", "インサーター", "ベルト", "その他"]
RESOURCES = ["iron-ore", "copper-ore", "coal", "stone", "crude-oil", "uranium-ore"]
RESULT_MAX = 4000  # 新しい結果の文字数
OLD_MAX = 400
RECENT = 3
KEEP = 16
PROMPT_TOKENS = 22000  # 残りは考えと返事に使う
SAY_MAX = 110
LOOKS_MAX = 5  # 続けて調べてよい回数。越えたら look を外す
CLOSING_CALLS = 8  # 時間が来てから、自分で締めるのを待つ回数


def tool(name, description, **props):
    return {"type": "function", "function": {"name": name, "description": description, "parameters": {
        "type": "object", "properties": {k: {"type": "string", "description": v} for k, v in props.items()},
        "required": list(props)}}}


TOOLS = [
    tool("act", "Say one line in Japanese, then run commands in the game.",
         say="実況のセリフ（日本語、90 字以内）", commands="1 行に 1 つの命令。例: walk 10 5\nplace inserter 12.5 4.5 north"),
    tool("look", "Look at the factory without moving.", query="例: map / bottleneck / grid 0 0 30 20 / peek 10.5 5.5"),
    tool("goal", "Set the current goal shown on screen.", text="いまの目標（20 字くらい）"),
    tool("memo", "Replace your notes. Only this text survives.", text="覚えておく事の全部（800 字以内）"),
]
FINISH = tool("finish", "Say the closing lines and end the episode.", say="まとめと「また見てね」（日本語、90 字以内）")


# 最初のあいさつは、話の前提（誰の工場を、なぜ遊ぶか）が決まっているので書いておく
OPENING = ["ボク、ずんだもんなのだ！いつもつむぎがFactorioを楽しそうに遊んでるから、ボクもちょっとやってみるのだ。",
           "これがつむぎの工場なのだ！とっても大きいのだ。今日だけ借りて、ロケットのじゅんびをボクが進めちゃうのだ。"]


class BadCommand(Exception):
    pass


def num(s):
    try:
        return float(s.strip("(),"))
    except ValueError:
        raise BadCommand(f"数字のはずの所が {s}")


def count(s):
    return max(1, int(num(s)))


def act_py(*args, timeout=900):
    p = subprocess.run([sys.executable, "bot/act.py", *map(str, args)], cwd=ROOT, capture_output=True, text=True, timeout=timeout)
    return (p.stdout + p.stderr).strip()


def parse(commands, dry=False):
    """1 行命令を act.py の task にする。"""
    tasks = []
    lines = [l.strip() for l in commands.replace("\\n", "\n").replace(";", "\n").splitlines()]
    for line in lines:
        line = re.sub(r"^[-*\d.]*\s+(?=[a-z])", "", re.sub(r"\s*(#|（).*$", "", line))
        if not line:
            continue
        w = line.replace(",", " ").split()
        op, a = w[0].lower(), w[1:]
        try:
            if op == "walk":
                tasks.append({"type": "walk", "position": [num(a[0]), num(a[1])], "radius": 1})
            elif op == "place":
                t = {"type": "place", "name": a[0], "position": [num(a[1]), num(a[2])]}
                if len(a) > 3:
                    if a[3].lower() not in DIRS:
                        raise BadCommand(f"向きは north east south west のどれか（{a[3]} ではない）")
                    t["direction"] = a[3].lower()
                tasks.append(t)
            elif op == "belt":
                x1, y1, x2, y2 = map(num, a[:4])
                if dry:
                    tasks.append({"type": "belt", "from": [x1, y1], "to": [x2, y2]})
                    continue
                out = ROOT / "logs" / "local-belt.json"
                out.unlink(missing_ok=True)
                said = act_py("belt_path", f"{x1},{y1}", f"{x2},{y2}", "--out", out)
                if not out.exists():
                    raise BadCommand(said[-300:])
                tasks += json.loads(out.read_text())
                out.unlink()
            elif op == "workshop":
                n = count(a[1]) if len(a) in (2, 4) else 5
                xy = [num(v) for v in a[-2:]] if len(a) > 2 else None
                tasks += workshop(a[0], xy, n, tasks) if not dry else [{"type": "workshop", "item": a[0]}]
            elif op in ("insert", "take"):
                tasks.append({"type": op, "item": a[0], "count": count(a[1]), "position": [num(a[2]), num(a[3])]})
            elif op == "mine":
                t = {"type": "mine", "name": a[0], "position": [num(a[1]), num(a[2])]}
                if len(a) > 3:
                    t["count"] = count(a[3])
                tasks.append(t)
            elif op == "craft":
                tasks.append({"type": "craft", "recipe": a[0], "count": count(a[1]) if len(a) > 1 else 1, "wait": False})
            elif op == "recipe":
                tasks.append({"type": "recipe", "position": [num(a[0]), num(a[1])], "recipe": a[2]})
            elif op == "wait":
                tasks.append({"type": "wait", "ticks": int(min(30, num(a[0])) * 60)})
            elif op == "shoot":
                tasks.append({"type": "shoot"})
            else:
                raise BadCommand("使えるのは workshop walk place belt insert take mine craft recipe wait shoot")
        except IndexError:
            raise BadCommand(f"「{line}」は言葉が足りない。決まりの形を見る") from None
        except BadCommand as e:
            raise BadCommand(f"「{line}」: {e}") from None
    if not tasks:
        raise BadCommand("commands が空")
    for i, t in enumerate(tasks):
        # 同じ手の中ですぐ使う品は、出来上がりを待ってから次へ進む
        if t["type"] == "craft" and any(t["recipe"] in (u.get("name"), u.get("item"), u.get("recipe")) for u in tasks[i + 1:]):
            t["wait"] = True
    return tasks


def workshop(item, xy, batches, before=()):
    """箱→インサーター→機械→インサーター→箱の小さな工場を、電気の届く空き地に置く task。隣り合う座標の計算はモデルにさせない"""
    if not re.fullmatch(r"[a-z0-9-]+", item):
        raise BadCommand(f"品名は英語の内部名（{item} ではない）")
    at = "{%s, %s}" % tuple(xy) if xy else '(function() local p=remote.call("claude","character").position return {p.x, p.y} end)()'
    said = lua(f'local ITEM, AT = "{item}", {at} ' + (ROOT / "local" / "workshop.lua").read_text())
    if not said.startswith("{"):
        raise BadCommand(said.removeprefix("NG "))
    w = json.loads(said)
    for n in w["need"]:
        # 同じ手の中で先に取る・作る分も、持っている物として数える
        n["have"] += sum(b["count"] for b in before if n["name"] in (b.get("item") if b["type"] == "take" else None, b.get("recipe") if b["type"] == "craft" else None))
    lack = [n["name"] for n in w["need"] if n["have"] < n["n"]]
    if lack:
        raise BadCommand("材料が手持ちにない。先に集める。" + "\n".join(where(n) for n in lack[:3]))
    cx, cy, top = w["x"], w["y"], w["top"]
    inbox = [cx, cy - 3 + top]
    times = min([batches] + [n["have"] // n["n"] for n in w["need"]])
    parts = {w["machine"]: 1, "inserter": 2, "wooden-chest": 2}
    raw = {"iron-gear-wheel": 10, "iron-plate": 9, "electronic-circuit": 6, "steel-plate": 2}  # 組立機を手で作る材料
    have = json.loads(lua('local c=remote.call("claude","character") local o={} for _,n in ipairs{"%s"} do o[n]=c.get_item_count(n) end '
                          'rcon.print(helpers.table_to_json(o))' % '","'.join([*parts, *raw])))
    for b in before:
        if b["type"] == "take" and b["item"] in have:
            have[b["item"]] += b["count"]
    if w["machine"] == "assembling-machine-2" and have[w["machine"]] < 1:
        short = [f"{n} が {k} 個（いま {have[n]} 個）。{where(n)}" for n, k in raw.items() if have[n] < k]
        if short:
            raise BadCommand("組立機がなく、作る材料も足りない。先に集める。\n" + "\n".join(short))
    tasks = [{"type": "craft", "recipe": n, "count": k - have[n], "wait": True} for n, k in parts.items() if have[n] < k]
    tasks.append({"type": "place", "name": w["machine"], "position": [w["mx"], w["my"]]})
    if w["machine"] != "stone-furnace":
        tasks.append({"type": "recipe", "position": [w["mx"], w["my"]], "recipe": item})
    else:
        tasks.append({"type": "insert", "item": "coal", "count": 10, "position": [w["mx"], w["my"]]})
    tasks += [{"type": "place", "name": "wooden-chest", "position": inbox},
              {"type": "place", "name": "inserter", "position": [cx, cy - 2 + top], "direction": "north"},
              {"type": "place", "name": "inserter", "position": [cx, cy + w["down"]], "direction": "north"},
              {"type": "place", "name": "wooden-chest", "position": [cx, cy + w["down"] + 1]}]
    tasks += [{"type": "insert", "item": n["name"], "count": int(n["n"] * times), "position": inbox, "optional": True} for n in w["need"]]
    workshop.built.append(f"{item} の小さな工場: 材料の箱 {tuple(inbox)}、機械 ({w['mx']}, {w['my']})、できた物の箱 ({cx}, {cy + w['down'] + 1})")
    return tasks


workshop.built = []


def lua(code):
    sys.path.insert(0, str(ROOT / "bot"))
    from rcon import RCON
    return RCON().lua(code).strip()


def clip(text, limit):
    return text if len(text) <= limit else text[:limit] + f"\n…（あと {len(text) - limit} 字は省いた。範囲や品名を絞って見る）"


def where(item):
    """持っていない品が、どの箱にあるか"""
    sys.path.insert(0, str(ROOT / "bot"))
    from rcon import RCON
    found = RCON().lua(
        f'local it="{item}" if not prototypes.item[it] then return end local o={{}} '
        'for _,e in pairs(game.surfaces[1].find_entities_filtered{force="player",type={"container","logistic-container"}}) do '
        'local n=e.get_item_count(it) if n>0 then o[#o+1]={n,e.position.x,e.position.y} end end '
        'table.sort(o,function(a,b) return a[1]>b[1] end) for i=1,math.min(3,#o) do o[i]=string.format("%d 個 (%g, %g)",o[i][1],o[i][2],o[i][3]) end '
        'rcon.print(table.concat(o,"、",1,math.min(3,#o)))').strip()
    if found:
        return f"{item} は箱にある: {found}。take で取ってから使う"
    return f"{item} は手持ちにも箱にもない。作り方:\n" + act_py("recipe", item)[:300]


def lacking(item):
    """手作りに足りない材料と、それがある箱。中間の品は手で作られるので、今ある物で足りるかだけを見る"""
    sys.path.insert(0, str(ROOT / "bot"))
    from rcon import RCON
    out = RCON().lua(
        f'local r=prototypes.recipe["{item}"] local c=remote.call("claude","character") if not r then return end local o={{}} '
        'local hand=false for _,k in pairs(r.categories) do hand=hand or c.prototype.crafting_categories[k] end if not hand then o[1]="*" end '
        'for _,i in pairs(r.ingredients) do if i.type=="fluid" then o[1]="*" elseif c.get_item_count(i.name)<i.amount then o[#o+1]=i.name end end '
        'rcon.print(table.concat(o," "))').split()
    if "*" in out:
        return f"{item} は手では作れない（かまどや機械で作る物）。" + where(item)
    return "足りない材料: " + "\n".join(where(i) for i in out[:3]) if out else ""


def look(query, last_tasks):
    w = query.replace(",", " ").split()
    if not w:
        return "query が空"
    op, a = w[0].lower(), w[1:]
    try:
        if op == "map":
            if not a:
                return act_py("map")
            hit = [s for s in SECTIONS if a[0] in s or s in a[0]]
            return act_py("map", "--section", hit[0]) if hit else "節の名前: " + " / ".join(SECTIONS)
        if op in ("grid", "area"):
            x1, y1, x2, y2 = map(num, a[:4])
            note = ""
            if op == "grid" and (abs(x2 - x1) > 40 or abs(y2 - y1) > 30):
                (x1, x2), (y1, y2) = sorted((x1, x2)), sorted((y1, y2))
                x2, y2 = min(x2, x1 + 40), min(y2, y1 + 30)
                note = "広すぎるので、左上の 40x30 マスだけ\n"
            return note + act_py(op, f"{x1:g},{y1:g}", f"{x2:g},{y2:g}", *(a[4:] if op == "area" else []))
        if op == "peek":
            return act_py("peek", f"{num(a[0]):g},{num(a[1]):g}")
        if op == "rate":
            return act_py("rate", "--1m", *a[:6])
        if op == "check":
            return act_py("check", json.dumps(last_tasks)) if last_tasks else "まだ失敗した操作はない"
        if op == "find" and (not a or a[0] not in RESOURCES):
            return "find で探せるのは " + " ".join(RESOURCES)
        if op in ("bottleneck", "recipe", "find", "research"):
            return act_py(op, *a[:3])
    except (IndexError, ValueError, BadCommand) as e:
        return f"query の形が違う: {query}（{e}）"
    return "使えるのは map bottleneck grid area peek rate recipe find research check"


NOISE = re.compile(r"^(tick=|inv:|research:|装備:|替えられる:|読み:|長さ:|話が約|操作が短い|「.*」と言っている)")


def tidy(out):
    return "\n".join(l for l in out.splitlines() if not NOISE.match(l)).strip() or "変わりなし"


def around(text):
    """失敗の文に出てくる場所のまわりの絵。小さなモデルは、見ずに同じ所へ置き直しがち。"""
    at = re.search(r"x = (-?[\d.]+), y = (-?[\d.]+)", text) or re.search(r"点 \((-?[\d.]+), (-?[\d.]+)\)", text)
    if not at:
        return ""
    x, y = int(float(at[1])), int(float(at[2]))
    return f"\nそのまわり（. が空き）:\n" + act_py("grid", f"{x - 12},{y - 7}", f"{x + 12},{y + 7}")


class Player:
    def __init__(self, args):
        self.a = args
        self.dir = ROOT / "logs" / args.episode
        self.dir.mkdir(parents=True, exist_ok=True)
        self.store = self.dir / "local-state.json"
        self.s = json.loads(self.store.read_text()) if self.store.exists() else {
            "calls": 0, "memo": "", "goal": "", "history": [], "minutes": 0.0, "says": [], "failed": [], "done": [], "looks": 0, "over": 0, "seconds": 0}
        self.rules = (ROOT / "local" / "RULES.md").read_text()
        self.direction = Path(args.direction).read_text()

    def save(self):
        self.store.write_text(json.dumps(self.s, ensure_ascii=False, indent=1))

    def log(self, event, **f):
        with (self.dir / "local.jsonl").open("a") as fh:
            fh.write(json.dumps({"at": datetime.now(timezone.utc).isoformat(), "event": event, **f}, ensure_ascii=False) + "\n")

    def state(self):
        if self.a.dry:
            return "位置 (41.5, 32.5)\n持ち物: transport-belt 90、inserter 108、assembling-machine-2 5、stone-furnace 39、coal 438\n研究: rocket-silo 54%"
        keep = [l for l in act_py("status").splitlines() if re.match(r"tick=|inv:|research:|ALERT|傷んだ", l)]
        return "\n".join(clip(l, 900) for l in keep)

    def places(self):
        """どこで何を作っているかの一覧。普通のプレイ担当が読む、前の話の地図の代わり。"""
        if self.a.dry:
            return "（試し）"
        sys.path.insert(0, str(ROOT / "bot"))
        from rcon import RCON
        return "\n".join(clip(l, 2600) for l in RCON().lua((ROOT / "local" / "places.lua").read_text()).strip().splitlines())

    def prompt(self):
        """枠に入るまで、結果を短く切って組み立てる。"""
        state = self.state() + "\n\n# 工場のどこに何があるか\n" + self.places()
        for limit in (RESULT_MAX, 2500, 1500, 800, 400):
            text = self.build(state, limit)
            ascii_ = sum(c < "\x80" for c in text)
            if ascii_ / 2.5 + (len(text) - ascii_) < PROMPT_TOKENS:
                break
        return text

    def build(self, state, limit):
        s = self.s
        hist = []
        for i, h in enumerate(s["history"]):
            recent = i >= len(s["history"]) - RECENT
            hist.append(f"[{h['n']}] {clip(h['call'], 700 if recent else 160)}\n→ {clip(h['result'], limit if recent else min(limit, OLD_MAX))}")
        parts = [
            "# 今回の方針（全部しなくてよい。できそうな物から）\n" + self.direction,
            "# いまの状態\n" + state,
            f"目標: {s['goal'] or 'まだない（goal で決める）'}\n動画の長さ: いま {s['minutes']:.1f} 分 / 目安 {self.a.minutes} 分",
            "# あなたのメモ\n" + (s["memo"] or "（空）"),
            "# この話であなたが作った工場（これ以外は、つむぎが前に作った物）\n" + ("\n".join(s["done"][-12:]) or "（まだない）"),
            "# 直近の操作と結果（下が新しい）\n" + ("\n".join(hist) or "（まだない。最初のあいさつは済んでいる。最初の act では、今回やってみたい事を話しながら動く）"),
        ]
        if s["says"]:
            parts.append("# 最近のセリフ（くり返さない）\n" + "\n".join(s["says"][-5:]))
        if s["looks"] >= 3:
            parts.append(f"**続けて {s['looks']} 回調べた。次は act で動く。**")
        if s["over"]:
            parts.append("**目安の長さになった。finish で締める。話すのは、上の「この話であなたが作った工場」と、うまくいかなかった事だけ。ロケットの発射台は、まだできていない。**")
        parts.append("次の一手を、道具を 1 つ呼んで答える。")
        return "\n\n".join(parts)

    def ask(self, tools):
        # いつも深く考えさせると、独り言をくり返して遅い。続けてつまずいた時だけ深くする
        last = [h["result"] for h in self.s["history"][-2:]]
        stuck = len(last) == 2 and all("FAIL" in r or "動かしていない" in r or "探せるのは" in r for r in last)
        think = self.a.think if self.a.think != "auto" else "medium" if stuck else "low"
        msg = self.reply(tools, think)
        if not msg.get("tool_calls") and think != "low":
            # 考えすぎて上限まで使うと、道具を呼ばずに終わる
            msg = self.reply(tools, "low")
        return msg

    def reply(self, tools, think):
        body = {"model": self.a.model, "stream": False, "think": think, "tools": tools, "keep_alive": "60m",
                "options": {"num_ctx": 32768, "num_predict": 3000, "temperature": self.a.temperature},
                "messages": [{"role": "system", "content": self.rules}, {"role": "user", "content": self.prompt()}]}
        for attempt in range(6):
            try:
                req = urllib.request.Request(self.a.url + "/api/chat", json.dumps(body).encode(), {"Content-Type": "application/json"})
                t0 = time.time()
                r = json.load(urllib.request.urlopen(req, timeout=900))
                break
            except OSError as e:
                # トンネルや相手の機械が一時的に切れても、撮影を捨てない
                print(f"つながらない（{e}）。30 秒後にもう一度", flush=True)
                time.sleep(30)
        else:
            sys.exit("Ollama につながらない。同じコマンドで続きから始められる")
        pin, out = r.get("prompt_eval_count") or 0, r.get("eval_count") or 0
        with (self.dir / "usage.jsonl").open("a") as fh:
            fh.write(json.dumps({"at": datetime.now(timezone.utc).isoformat(), "input": pin, "output": out, "seconds": round(time.time() - t0, 1)}) + "\n")
        self.log("reply", message=r["message"], input=pin, output=out)
        return r["message"]

    def bad_say(self, say):
        if not re.search(r"[ぁ-んァ-ヶ]", say):
            return "say は日本語で話す"
        if len(say) > SAY_MAX:
            return f"say が {len(say)} 字ある。90 字以内にする"
        if re.search(r"\d+\.\d", say):
            return "say に座標がある。場所は「北の工場のとなり」のように言葉で言う"
        if words := [w for w in re.findall(r"[A-Za-z][A-Za-z-]+", say) if w != "Factorio"]:
            return f"say に英語（{'、'.join(words[:3])}）がある。日本語の名前で言う（ore は鉱石、belt はベルト）"
        return None

    def run(self, name, arg):
        s = self.s
        if name == "goal":
            s["goal"] = str(arg.get("text", ""))[:40]
            if not self.a.dry:
                act_py("goal", s["goal"])
            return "目標を決めた"
        if name == "memo":
            s["memo"] = clip(str(arg.get("text", "")), 1000)
            return "メモを書き換えた"
        if name == "look":
            s["looks"] += 1
            return "（試し）" if self.a.dry else look(str(arg.get("query", "")), s["failed"])
        if name == "finish":
            say = str(arg.get("say", ""))
            if e := self.bad_say(say):
                return e
            if re.search(r"(発射台|ロケット)[^。！]*(完成|できた|できあが)", say) and not re.search(r"(なかった|ない|まだ)", say):
                return "発射台はまだできていない。本当にした事だけを話す"
            if not s["over"]:
                return "まだ短い。目安の長さになるまで続ける"
            if not self.a.dry:
                act_py("say", say)
            return "END"
        if name != "act":
            return "使える道具は act look goal memo" + (" finish" if s["over"] else "")
        say = str(arg.get("say", "")).strip().replace("\n", "")
        if say.count("｜") + say.count("|") > 1:
            head, *rest = re.split(r"[｜|]", say)
            say = head + "｜" + "".join(rest)
        say = say.strip("｜|")
        if e := self.bad_say(say):
            return "動かしていない。" + e
        cmds = arg.get("commands", "")
        workshop.built = []
        try:
            tasks = parse("\n".join(map(str, cmds)) if isinstance(cmds, list) else str(cmds), self.a.dry)
        except BadCommand as e:
            return f"動かしていない。{e}" + ("" if self.a.dry else around(str(e)))
        s["looks"] = 0
        built, workshop.built = workshop.built, []
        if self.a.dry:
            s["says"].append(say)
            return "ok " + json.dumps(tasks, ensure_ascii=False)
        # 同じセリフは話さずに操作だけする
        told = say in s["says"]
        out = act_py("do", *([] if told else ["--say", say]), json.dumps(tasks, ensure_ascii=False))
        s["failed"] = tasks if "FAIL" in out else []
        if told:
            out += "\n前と同じセリフなので話さなかった。次は違うセリフにする"
        elif "セリフの記録を取り消した" not in out and "何も積んでいない" not in out:
            s["says"].append(say)
        out = re.sub(r"目標を (\d+) 場面替えていない.*", r"目標を \1 場面替えていない。次は goal で今の目標を決める", out)
        if "棚上げ" in out or "interrupted" in out:
            out += "\n敵が来た。shoot で倒すか、離れる"
            act_py("do", "--drop", '[{"type":"wait","ticks":1}]')
        if built and not re.search(r"FAIL (place|craft|recipe)", out):
            s["done"] += built
            out += "\n" + "\n".join(built) + "。材料の箱に足せば作り続ける。できた物は take で取る"
        if "cannot place" in out:
            out += around(out[out.index("cannot place"):])
        if m := re.search(r"need \d+ (\S+) in inventory", out):
            out += "\n" + where(m[1])
        if "cannot craft" in out:
            item = re.search(r"cannot craft (\S+)", out)[1]
            out += "\n" + (lacking(item) or act_py("recipe", item)[:300])
        return tidy(out)

    def minutes(self):
        if self.a.dry:
            return self.s["minutes"] + 0.5
        p = subprocess.run([sys.executable, "video/estimate.py", self.a.episode], cwd=ROOT, capture_output=True, text=True)
        m = re.search(r"今の見込み (\d+)分(\d+)秒", p.stdout)
        if not m:
            sys.exit("動画の長さを見積もれない: " + p.stderr[-300:])
        return int(m[1]) + int(m[2]) / 60

    def play(self):
        s = self.s
        if not s["calls"] and not s["says"]:
            for line in OPENING:
                if not self.a.dry:
                    act_py("say", line)
                s["says"].append(line)
        while True:
            s["over"] = s["over"] or int(s["minutes"] >= self.a.minutes or s["calls"] >= self.a.calls or s["seconds"] >= self.a.hours * 3600)
            closing = s["over"] > CLOSING_CALLS
            t0 = time.time()
            tools = [t for t in TOOLS if t["function"]["name"] != "look" or s["looks"] < LOOKS_MAX]
            msg = self.ask([FINISH] if closing else tools + ([FINISH] if s["over"] else []))
            s["calls"] += 1
            s["seconds"] += time.time() - t0
            s["over"] += bool(s["over"])
            call = (msg.get("tool_calls") or [{}])[0].get("function") or {}
            name, arg = call.get("name", ""), call.get("arguments") or {}
            if not name:
                shown, result = "（道具を呼ばなかった）" + (msg.get("content") or "")[:200], "文章だけでは何も起きない。道具を 1 つ呼ぶ"
            else:
                shown, result = name + " " + json.dumps(arg, ensure_ascii=False), self.run(name, arg)
            if result != "END" and [h["call"] for h in s["history"][-2:]] == [shown, shown]:
                result += "\n同じ事を 3 回続けた。別の手にする"
            s["history"] = (s["history"] + [{"n": s["calls"], "call": shown, "result": result}])[-KEEP:]
            self.log("step", n=s["calls"], call=shown, result=result)
            print(f"[{s['calls']}] {shown[:260]}\n   → {result[:260]}", flush=True)
            if s["calls"] % 4 == 0:
                s["minutes"] = self.minutes()
                print(f"   動画 {s['minutes']:.1f} 分", flush=True)
            self.save()
            if result == "END" or s["over"] > CLOSING_CALLS + 12:
                break
        if not self.a.dry:
            print(act_py("map", f"logs/{self.a.episode}/map.md")[:200])
            print(act_py("save", f"{self.a.episode}-end"))
        print(f"終わり: {s['calls']} 回、動画の見込み {self.minutes():.1f} 分")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("episode")
    ap.add_argument("--direction", required=True)
    ap.add_argument("--model", default="gpt-oss-32k")
    ap.add_argument("--url", default="http://127.0.0.1:11434")
    ap.add_argument("--minutes", type=float, default=14)
    ap.add_argument("--calls", type=int, default=400)
    ap.add_argument("--hours", type=float, default=7, help="モデルの返事を待った時間の合計がこれを越えたら締める")
    ap.add_argument("--think", default="auto", choices=["auto", "low", "medium", "high"])
    ap.add_argument("--temperature", type=float, default=0.7)
    ap.add_argument("--dry", action="store_true")
    args = ap.parse_args()
    current = (ROOT / "logs" / "current-episode").read_text().strip()
    if not args.dry and current != args.episode:
        sys.exit(f"logs/current-episode は {current}。{args.episode} を遊ぶなら書き換える")
    Player(args).play()


if __name__ == "__main__":
    main()
