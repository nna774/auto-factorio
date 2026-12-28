"""ゲームの盤面から、工場の地図（Markdown）を作る。act.py map から呼ぶ。"""
import json
from collections import Counter, defaultdict
from pathlib import Path

LUA = Path(__file__).with_name("map.lua")
# 16 方向の direction を読める名前にする（2.x は north=0, east=4, south=8, west=12）。
DIRS = {0: "北", 4: "東", 8: "南", 12: "西"}
# 異常として一覧に出す状態。working や、組立機の材料待ちのような平常の状態は出さない。
ENEMY_NEAR = 30  # 建物からこのマス数（縦横の和）以内の群れを困りごとに出す
LOW_FUEL = 3  # 燃料の残りがこれ未満なら困りごとに出す
TROUBLE = {"no_fuel", "no_power", "low_power", "full_output", "waiting_for_space_in_destination",
           "no_minable_resources", "no_input_fluid", "no_ingredients", "disabled", "marked_for_deconstruction"}


LISTS = ("belts", "entities", "resources")


def fetch(r):
    out = r.lua(LUA.with_name("guarded.lua").read_text() + LUA.read_text())
    try:
        # Lua の空テーブルは JSON で {} になる
        m = {k: [] if v == {} and k in LISTS else v for k, v in json.loads(out).items()}
    except json.JSONDecodeError:
        raise SystemExit(f"地図を取れなかった（キャラクターが死んでいないか確かめる）: {out.strip()[:200]}")
    m["wasted"], m["narrow"] = belt_speed(r)
    m["outside"] = outside_walls(r)
    m["train_fuel"] = train_fuel(r)
    return m


def items(d):
    return "、".join(f"{k}×{v}" for k, v in sorted(d.items(), key=lambda kv: -kv[1])) if d else "空"


def at(p):
    return f"({p[0]:g}, {p[1]:g})"


def drop_lanes(e):
    """置き場がなくて止まった採掘機なら、落とし先のベルトの車線の中身を添える（片方の車線が別の物で埋まっていることが多い）。"""
    lanes = e.get("drop_lanes")
    if e.get("status") != "waiting_for_space_in_destination" or not isinstance(lanes, list):
        return ""
    return "（落とし先のベルト: " + " / ".join(f"{side} {items(t) if t else '空'}" for side, t in zip(("左", "右"), lanes)) + "）"


LANE_FULL = 4  # 普通のベルト 1 本の 1 車線に載る数


def lane_jam(lane):
    """車線の終わりから続けて満杯のベルトの本数。3 本以上なら詰まりとみなす。"""
    n = 0
    for t in reversed(lane):
        if sum(t.values()) < LANE_FULL:
            break
        n += 1
    return n if n >= 3 else 0


def belt_paths(belts):
    """つながったベルトを、始点から終点までの経路にまとめる。"""
    by_unit = {b["unit"]: b for b in belts}
    has_input = {o for b in belts for o in b["outputs"]}
    paths, seen = [], set()
    starts = [b for b in belts if b["unit"] not in has_input] + belts
    for b in starts:
        if b["unit"] in seen:
            continue
        path, cur = [], b
        while cur and cur["unit"] not in seen:
            seen.add(cur["unit"])
            path.append(cur)
            nxt = [by_unit[o] for o in cur["outputs"] if o in by_unit]
            cur = nxt[0] if nxt else None
        paths.append(path)
    return paths


def resource_patches(cells):
    """16 マス単位の集計を、隣り合うものどうしで鉱床にまとめる。"""
    by_name = defaultdict(dict)
    for c in cells:
        by_name[c["name"]][(c["cx"], c["cy"])] = c
    patches = []
    for name, grid in by_name.items():
        seen = set()
        for key in grid:
            if key in seen:
                continue
            stack, group = [key], []
            seen.add(key)
            while stack:
                k = stack.pop()
                group.append(grid[k])
                for dx in (-1, 0, 1):
                    for dy in (-1, 0, 1):
                        n = (k[0] + dx, k[1] + dy)
                        if n in grid and n not in seen:
                            seen.add(n)
                            stack.append(n)
            tiles = sum(g["tiles"] for g in group)
            patches.append({"name": name, "amount": sum(g["amount"] for g in group), "tiles": tiles,
                            # 遠い所は数えていない。第 50 話は、減った分を敵がいる印と読み違えた
                            "free": None if any(g.get("far") for g in group) else sum(g.get("free", 0) for g in group),
                            "box": (min(g.get("x0", 0) for g in group), min(g.get("y0", 0) for g in group),
                                    max(g.get("x1", 0) for g in group), max(g.get("y1", 0) for g in group)),
                            "center": (sum(g["sx"] for g in group) / tiles, sum(g["sy"] for g in group) / tiles)})
    return sorted(patches, key=lambda p: (p["name"], -p["amount"]))


DIR_NAME = {0: "北", 4: "東", 8: "南", 12: "西"}
SRC_NAME = {"mining-drill": "掘削機", "inserter": "インサーター"}


def passes(flt, it):
    """flt は None（何でも通す）か ("only", 品の集まり) か ("not", 品の集まり)。"""
    if flt is None:
        return True
    kind, names = flt
    return (it in names) if kind == "only" else (it not in names)


def split_rule(a, b):
    """分配器の入口の車線 a から出口の車線 b へ通す物。絞り込みの品は優先の側の出口だけへ、ほかは反対側だけへ行く。
    分配器の車線は 1〜4 が入口、5・6 が左の出口、7・8 が右の出口。
    分配器の手前のベルトの車線が、分配器の出口の車線へ直接つながっていることもある。"""
    if b.get("type") != "splitter" or not b.get("split_filter") or b["i"] < 5:
        return None
    same = a.get("type") == "splitter" and a["id"].split(":")[0] == b["id"].split(":")[0]
    if same and a["i"] >= 5:
        return None
    side = "left" if b["i"] <= 6 else "right"
    names = {b["split_filter"]}
    return ("only", names) if side == b.get("split_priority", "left") else ("not", names)


def lane_came(m):
    """車線ごとに「上流から来うる物」と、その元（最大 3 つ）を出す。返り値は (車線, 来うる物, 車線の辺)。"""
    lanes = {l["id"]: l for l in m.get("lanes") or []}
    edges = defaultdict(list)  # 車線 → [(次の車線, 通す物の絞り込み)]
    for l in lanes.values():
        for o in l["outs"]:
            if o in lanes:
                edges[l["id"]].append((o, split_rule(l, lanes[o])))
    came = defaultdict(lambda: defaultdict(set))  # 車線 → 物 → 元（最大 3 つ）
    work = []
    for src in m.get("lane_sources") or []:
        to = src["to"]
        if to not in lanes:
            continue
        flt = ("only", set(src["filter"])) if src.get("filter") else None
        if src.get("from"):
            for f in src["from"]:
                if f in lanes:
                    edges[f].append((to, flt))
            continue
        for it in src.get("items") or []:
            if passes(flt, it):
                came[to][it].add(f"{SRC_NAME.get(src['kind'], src['kind'])} {at(src['position'])}")
                work.append(to)
    while work:
        lid = work.pop()
        for nxt, flt in edges[lid]:
            changed = False
            for it, org in list(came[lid].items()):
                if not passes(flt, it):
                    continue
                fresh = it not in came[nxt]
                cur = came[nxt][it]
                before = len(cur)
                for o in sorted(org):
                    if len(cur) < 3:
                        cur.add(o)
                changed = changed or fresh or len(cur) != before
            if changed:
                work.append(nxt)
    return lanes, came, edges


AMMO = {"firearm-magazine", "piercing-rounds-magazine", "uranium-rounds-magazine"}


def dry_turrets(m):
    """弾を入れるインサーターはあるが、上流のどこからも弾が来ないタレット。"""
    _, came, _ = lane_came(m)
    ents = {tuple(e["position"]): e for e in m["entities"]}
    feed = defaultdict(set)
    fed = set()
    for l in m.get("links") or []:
        if not l.get("to_ent"):
            continue
        p = tuple(l["to_ent"])
        fed.add(p)
        one = set(l.get("items") or [])
        for fl in l.get("from_lanes") or []:
            one |= set(came.get(fl, {}))
        if l.get("from_ent"):
            e = ents.get(tuple(l["from_ent"])) or {}
            one |= set(e.get("output") or {}) | set(e.get("contents") or {})
            if e.get("recipe"):
                one.add(e["recipe"])
        if l.get("filter"):
            one &= set(l["filter"])
        feed[p] |= one
    return [e for e in m["entities"] if e["type"] == "ammo-turret"
            and tuple(e["position"]) in fed and not (feed[tuple(e["position"])] & AMMO)]


def lane_mixes(m):
    """2 種類以上が来る車線の頭（混ざり始める所）を返す。
    今乗っている物でなく、掘削機・インサーターとベルトのつながりから見るので、物が流れる前に分かる。"""
    lanes, came, edges = lane_came(m)
    preds = defaultdict(list)
    for a, outs in edges.items():
        for b, _ in outs:
            preds[b].append(a)
    mixes = []
    for lid, its in came.items():
        if len(its) < 2:
            continue
        mine = set(its)
        if any(set(came[p]) == mine for p in preds[lid] if p in came):
            continue
        mixes.append((lanes[lid], its))
    return mixes


def lane_label(l):
    side = {1: "左", 2: "右"}.get(l["i"]) if l["type"] == "transport-belt" else None
    d = DIR_NAME.get(l["direction"], "")
    return f"{at(l['position'])} {d}向きの" + (f"{side}の車線" if side else f"車線 {l['i']}")


STATUS_JA = {"working": "動いている", "no_ingredients": "材料待ち", "no_input_fluid": "液体待ち",
             "full_output": "出口が一杯", "waiting_for_space_in_destination": "出口が一杯",
             "no_power": "電気がない", "low_power": "電気が足りない", "no_fuel": "燃料切れ",
             "waiting_for_source_items": "取る物待ち", "no_minable_resources": "掘り尽くした",
             "item_ingredient_shortage": "材料待ち", "disabled_by_control_behavior": "回路で止めている"}


def trace(m, x, y, depth=3):
    """(x, y) の建物か車線について、上流（どこから何が来るか）と下流（どこへ行くか）をたどる。
    止まっている組立機なら、材料ごとに元が見つかるかも出す。"""
    lanes, came, _ = lane_came(m)
    ents = {tuple(e["position"]): e for e in m["entities"]}
    tiles = {tuple(t["position"]): t for t in m.get("belt_tiles") or []}
    links = m.get("links") or []
    into_ent, out_ent, into_lane, out_lane = (defaultdict(list) for _ in range(4))
    for l in links:
        if l.get("to_ent"):
            into_ent[tuple(l["to_ent"])].append(l)
        if l.get("to_lane"):
            into_lane[l["to_lane"]].append(l)
        if l.get("from_ent"):
            out_ent[tuple(l["from_ent"])].append(l)
        for fl in l.get("from_lanes") or []:
            out_lane[fl].append(l)
    preds = defaultdict(list)
    for lid, ln in lanes.items():
        for o in ln["outs"]:
            preds[o].append(lid)

    def st(s):
        return "" if not s or s == "normal" else STATUS_JA.get(s, s)

    def ent_label(p, name=None):
        e = ents.get(tuple(p))
        if not e:
            return f"{name or '?'} {at(p)}"
        bits = [st(e.get("status"))]
        if e.get("recipe"):
            bits.append(f"レシピ {e['recipe']}")
        for k in ("output", "contents"):
            if e.get(k):
                bits.append(f"中身 {items(e[k])}")
        return f"{e['name']} {at(p)}（{'、'.join(b for b in bits if b)}）"

    def lane_text(lid):
        ln = lanes.get(lid)
        if not ln:
            return f"車線 {lid}"
        now = "、".join(ln["items"]) if ln["items"] else "空"
        can = "、".join(sorted(came.get(lid, {}))) or "なし"
        return f"{lane_label(ln)}（来うる物: {can} / 今: {now}）"

    def link_label(l):
        kind = SRC_NAME.get(l["kind"], l["kind"])
        extra = f"、{'・'.join(l['items'])}を掘る" if l.get("items") else ""
        flt = f"、絞り込み {'・'.join(l['filter'])}" if l.get("filter") else ""
        return f"{kind} {at(l['position'])}（{st(l.get('status'))}{extra}{flt}）"

    out = []
    seen = set()

    def up_lane(lid, d, ind):
        if d <= 0 or lid in seen:
            return
        seen.add(lid)
        for l in into_lane[lid][:6]:
            if l.get("from_lanes"):
                fls = [fl for fl in l["from_lanes"] if came.get(fl)] or l["from_lanes"][:1]
                for fl in fls[:2]:
                    out.append(f"{ind}← {link_label(l)} ← " + lane_text(fl))
                    up_lane(fl, d - 1, ind + "  ")
            elif l.get("from_ent"):
                out.append(f"{ind}← {link_label(l)} ← " + ent_label(l["from_ent"], l.get("from_name")))
                up_ent(tuple(l["from_ent"]), d - 1, ind + "  ")
            else:
                out.append(f"{ind}← {link_label(l)}")
        for p in preds[lid][:4]:
            out.append(f"{ind}← ベルト " + lane_text(p))
            up_lane(p, d - 1, ind + "  ")
        if not into_lane[lid] and not preds[lid]:
            out.append(f"{ind}（この車線の頭。入ってくる物がない）")

    def up_ent(p, d, ind):
        if d <= 0 or p in seen:
            return
        seen.add(p)
        ls = into_ent[p]
        for l in ls[:8]:
            if l.get("from_lanes"):
                fls = [fl for fl in l["from_lanes"] if came.get(fl)] or l["from_lanes"][:1]
                for fl in fls[:2]:
                    out.append(f"{ind}← {link_label(l)} ← " + lane_text(fl))
                    up_lane(fl, d - 1, ind + "  ")
            elif l.get("from_ent"):
                out.append(f"{ind}← {link_label(l)} ← " + ent_label(l["from_ent"], l.get("from_name")))
                up_ent(tuple(l["from_ent"]), d - 1, ind + "  ")
            else:
                out.append(f"{ind}← {link_label(l)}")
        if not ls:
            out.append(f"{ind}（入れるインサーター・掘削機がない。手で入れている）")

    def down_lane(lid):
        # 分配器で分かれるので、全部の行き先をたどる。取っていくインサーターと、ベルトの終わりを出す
        todo, done, n = [lid], set(), 0
        start = len(out)
        while todo and n < 400:
            cur = todo.pop(0)
            if cur in done:
                continue
            done.add(cur)
            n += 1
            for l in out_lane[cur][:6]:
                tgt = lane_text(l["to_lane"]) if l.get("to_lane") else ent_label(l["to_ent"], l.get("to_name")) if l.get("to_ent") else "地面"
                out.append(f"  → {link_label(l)} → {tgt}")
            nxt = [o for o in lanes.get(cur, {}).get("outs", []) if o in lanes]
            if not nxt:
                out.append(f"  → ここで終わり: {lane_text(cur)}")
            todo += nxt
        if len(out) - start > 15:
            rest = len(out) - start - 15
            del out[start + 15:]
            out.append(f"  → ほか {rest} 件（`trace` を下流の升に打つと続きが見える）")

    def supplies(p, d=3):
        """その建物へ来うる物の集まり。箱なら、今の中身に加えて箱へ入れているものもたどる。"""
        got = set()
        for l in into_ent[p]:
            one = set(l.get("items") or [])
            for fl in l.get("from_lanes") or []:
                one |= set(came.get(fl, {}))
            if l.get("from_ent"):
                q = tuple(l["from_ent"])
                e = ents.get(q) or {}
                one |= set(e.get("output") or {}) | set(e.get("contents") or {})
                if e.get("recipe"):
                    one.add(e["recipe"])
                if d > 0 and e.get("type") in ("container", "logistic-container"):
                    one |= supplies(q, d - 1)
            if l.get("filter"):
                one &= set(l["filter"])
            got |= one
        return got

    # (x, y) を覆う建物を探す。なければその升のベルト
    target = None
    for e in m["entities"]:
        w, h = e.get("w") or 1, e.get("h") or 1
        if abs(e["position"][0] - x) <= w / 2 and abs(e["position"][1] - y) <= h / 2 and e["type"] not in ("wall", "gate"):
            target = e
            break
    if target:
        p = tuple(target["position"])
        out.append(f"# {ent_label(p)}")
        if target.get("ingredients"):
            have = supplies(p)
            miss = [i for i in target["ingredients"] if i not in have]
            out.append("材料: " + "、".join(f"{i}（{'元が見つからない' if i in miss else '元あり'}）" for i in target["ingredients"]))
        out.append("")
        out.append("## 上流（どこから来るか）")
        up_ent(p, depth, "  ")
        out.append("")
        out.append("## 下流（どこへ行くか）")
        for l in out_ent[p][:8]:
            tgt = lane_text(l["to_lane"]) if l.get("to_lane") else ent_label(l["to_ent"], l.get("to_name")) if l.get("to_ent") else "地面"
            out.append(f"  → {link_label(l)} → {tgt}")
        if not out_ent[p]:
            out.append("  （取り出すインサーターがない）")
        return "\n".join(out)
    t = tiles.get((int(x // 1) + 0.5, int(y // 1) + 0.5))
    if not t:
        return f"({x}, {y}) に建物もベルトもない"
    out.append(f"# {t['name']} {at(t['position'])}")
    for lid in t["lanes"][:2]:
        out.append("")
        out.append(f"## {lane_text(lid)}")
        for it, org in sorted(came.get(lid, {}).items()):
            out.append(f"  {it} の元: {'・'.join(sorted(org))}")
        out.append("  上流:")
        up_lane(lid, depth, "    ")
        out.append("  下流:")
        down_lane(lid)
    return "\n".join(out)


def belt_speed(r):
    """速いベルトが生きていない所と、速い線の途中の遅い所。流れ込める最大の量から出すので、数は実際の流れではない"""
    out = json.loads(r.lua(LUA.with_name("belt_speed.lua").read_text()))
    # 1〜2 枚だけの物は、合流の手前や線の始まりで出るだけなので省く
    return [w for w in out["wasted"] or [] if w["count"] >= 3 or "underground" in w["name"]], list(out["narrow"] or [])


def train_fuel(r):
    """燃料が切れたか、もうすぐ切れる自動運転の列車を、1 本 1 行で返す。前後に機関車がある列車は、片方だけ切れても止まる"""
    return [f"列車 {t['id']}（{t['stations']}）: "
            + "、".join(f"機関車 ({l['at'][0]:.0f}, {l['at'][1]:.0f}) " + (f"残り {l['fuel']} 個" if l["fuel"] else "燃料切れ") for l in t["low"])
            + ("。【線路の途中で止まっている】" if t["stuck"] else "")
            for t in json.loads(r.lua(LUA.with_name("train_fuel.lua").read_text()))]


def outside_walls(r):
    """どの拠点も含め、壁の外にある設備の [名前, x, y]"""
    return list(json.loads(r.lua(walls_lua(json_out=True))))


def walls_lua(near="nil", every=False, json_out=False):
    code = LUA.with_name("walls.lua").read_text()
    for word, value in (("NEAR", near), ("ALL", str(every).lower()), ("JSON", str(json_out).lower())):
        code = code.replace(word, value)
    return code


def wasted_text(w):
    return f"{w['name']} {w['count']} 個 {w['from']}〜{w['to']}（入る量は最大でも 1 分 {w['cap']} 個）"


def render(m):
    ents = m["entities"]
    by_type = defaultdict(list)
    for e in ents:
        by_type[e["type"]].append(e)
    lines = [f"# 工場の地図（tick {m['tick']}）", ""]
    ch = m["character"]
    lines += [f"- キャラクター: {at(ch['position'])}", f"- 手持ち: {items(ch['inventory'])}"]
    if m.get("research"):
        lines.append(f"- 研究中: {m['research']['name']}（{m['research']['progress'] * 100:.0f}%）")
        rs = m["research"]
        if rs.get("labs"):
            need = "、".join(f"{p['name']} {p['per_min']:.0f}" for p in rs["packs"])
            lines.append(f"- 研究所: {rs['labs']} 台（動いている {rs['working']} 台）。全部動けば 1 分に {need} 個使う"
                         "（パックの生産がこれより少なければパックが律速、多ければ研究所が律速）")
    lines.append(f"- 研究済み: {'、'.join(sorted(m['researched']))}")
    lines.append(f"- 電柱: {m['poles']} 本")
    for nw in sorted(m.get("power") or [], key=lambda n: -n["cap"])[:3]:
        cap, now = nw["cap"] / 1e6, nw["now"] / 1e6
        kind = "、".join(k for k in ((f"発電機 {nw['gens']} 台" + (f"（うち {nw['dry']} 台は蒸気が来ていない。出せる量に数えていない）" if nw.get("dry") else "") if nw["gens"] else ""), (f"太陽光 {nw['solar']} 枚" if nw["solar"] else "")) if k)
        lines.append(f"- 発電 {at(nw['at'])} のあたりの電力網: 使用 {now:.1f}MW / 出せる量 {cap:.1f}MW"
                     + (f"（{now / cap * 100:.0f}%）" if cap > 0 else "") + f"、{kind}"
                     + ("。太陽光だけなので夜は止まる" if nw["solar"] and not nw["gens"] else ""))
    weak = sum(e.get("status") in ("low_power", "no_power") for e in m["entities"])
    dry = len(m.get("boilers_no_fuel") or [])
    if m.get("boilers") and (coal := m.get("coal")):
        lines.append(f"- 石炭（直近 10 分の 1 分あたり）: 作る {coal['made']:.0f} / 使う {coal['used']:.0f}"
                     + ("（【足りない。このままだと停電する】）" if coal["used"] > coal["made"] else ""))
    if dry or weak:
        lines.append(f"- 発電の注意: 燃料切れのボイラー {dry} / 全 {m.get('boilers', 0)} 台、電気が足りない設備 {weak} 台（「出せる量」は、ボイラーに燃料がある時の数）")
    if m.get("reactors_no_fuel"):
        lines.append("- 燃料切れの原子炉: " + "、".join(at(p) for p in m["reactors_no_fuel"]))
    stock = defaultdict(list)
    for e in by_type["container"]:
        for name, n in (e.get("contents") or {}).items():
            stock[name].append((n, e["position"]))
    if stock:
        def where(v):
            v = sorted(v, key=lambda t: -t[0])
            return "、".join(f"{n} 個 {at(p)}" for n, p in v[:3]) + ("、…" if len(v) > 3 else "")
        lines.append("- 箱の在庫（近ければ手で作るよりここから `take` する）: "
                     + " / ".join(f"{name} 計 {sum(n for n, _ in v)}（{where(v)}）"
                                  for name, v in sorted(stock.items(), key=lambda kv: -sum(n for n, _ in kv[1]))))

    # 燃料や材料を満タンまで入れて待つインサーターは平常なので外す。
    trouble = [e for e in ents if e.get("status") in TROUBLE
               and not (e["type"] == "inserter" and e["status"] == "waiting_for_space_in_destination")]
    lines += ["", "## 止まっている・詰まっている設備", ""]
    lines += [f"- 燃料の少ない{t}" for t in m.get("train_fuel") or []]
    weak = sum(e["status"] in ("low_power", "no_power") for e in trouble)
    if weak >= 5:
        lines.append(f"- 電気が足りない・来ていない設備が {weak} 台。発電（ボイラー・蒸気機関）が足りているか、電柱がつながっているか見る")
    for nw in m.get("power") or []:
        if nw["cap"] > 0 and nw["now"] / nw["cap"] >= 0.85 and nw["gens"]:
            lines.append(f"- 電力網 {at(nw['at'])} のあたりは、出せる量の {nw['now'] / nw['cap'] * 100:.0f}% を使っている（{nw['now'] / 1e6:.1f}/{nw['cap'] / 1e6:.1f}MW）。設備を足す前に発電を足す")
    if m.get("boilers_no_fuel"):
        lines.append(f"- 石炭切れのボイラー {len(m['boilers_no_fuel'])} 台: " + "、".join(at(p) for p in m["boilers_no_fuel"][:10]) + "（石炭のベルトと分配器の優先を見る）")
    # 同じ名前・同じ状態が並ぶ時は 1 行にまとめる（全部並べると長く、読むたびにトークンを食う）
    groups = defaultdict(list)
    if empty := sorted((e for e in trouble if e["status"] == "no_minable_resources"), key=lambda e: e["position"]):
        lines.append(f"- 掘り尽くした掘削機 {len(empty)} 台（もう何も掘れない。近くを通る時に `mine` で外し、新しい鉱山で使う）: "
                     + "、".join(at(e["position"]) for e in empty))
    for e in trouble:
        if e["status"] == "no_minable_resources":
            continue
        groups[(e["name"], e["status"])].append(e)
    for (name, status), es in groups.items():
        if len(es) > 3 and not any(drop_lanes(e) for e in es):
            lines.append(f"- {name}: {status} {len(es)} 台 " + "、".join(at(e["position"]) for e in es[:4]) + "、…")
        else:
            lines += [f"- {e['name']} {at(e['position'])}: {e['status']}" + drop_lanes(e) for e in es]
    if not trouble:
        lines.append("- なし")
    # 燃料の通り道が途切れると、止まる前に燃料の残りが一斉に減る
    # インサーターが補う設備は普段 5 個で落ち着く。燃料式インサーター自身は普段 1 個なので外す。
    low = [e for e in ents if isinstance(e.get("fuel"), dict) and e.get("status") not in TROUBLE
           and e["type"] != "inserter"
           and sum(e["fuel"].values()) < LOW_FUEL]
    if low:
        kinds = Counter(e["name"] for e in low)
        lines.append(f"- 燃料が残り {LOW_FUEL} 個未満: " + "、".join(f"{n} {c} 台" for n, c in kinds.most_common())
                     + "（" + "、".join(at(e["position"]) for e in low[:8]) + ("ほか" if len(low) > 8 else "") + "）")

    # 巣のまわりでたむろする群れは平常。建物の近くまで来た群れだけを困りごとに出す。
    near = []
    for g in m.get("enemies") or []:
        d = min((abs(g["position"][0] - e["position"][0]) + abs(g["position"][1] - e["position"][1]) for e in ents), default=9999)
        if d <= ENEMY_NEAR:
            near.append((g, d))
    for g, d in near:
        lines.append(f"- 敵の群れ {at(g['position'])}: {g['count']} 匹、建物から約 {d:.0f} マス（近づかず、タレットを用意する）")
    # 汚染が届いている巣は、汚染を吸って襲撃の群れを出す。建物から 150 マス以内の巣も、汚染が広がればすぐそうなる
    bn = defaultdict(list)
    for n in m.get("base_nests") or []:
        bn[(round(n["position"][0] / 32), round(n["position"][1] / 32))].append(n)
    spots = []
    for k, ns in bn.items():
        pol = sum(n["pollution"] for n in ns)
        ds = [n["dist"] for n in ns if n.get("dist") is not None]
        spots.append((pol, min(ds) if ds else None, k, len(ns), any(n.get("new") for n in ns)))
    spots.sort(key=lambda t: (not t[4], -t[0], t[1] if t[1] is not None else 9999))
    if spots:
        lines.append(f"- 基地のそばの巣 {len(spots)} か所（汚染が届いている巣は襲撃の群れを出し続ける。片付けると襲撃が減る）: "
                     + "、".join(f"({k[0] * 32}, {k[1] * 32}) 巣 {n}"
                                 + ("・新しくできた" if new else "")
                                 + (f"・汚染 {pol}" if pol else "")
                                 + (f"・建物から {d} マス" if d is not None else "")
                                 for pol, d, k, n, new in spots[:10]))
    if hoards := m.get("hoards"):
        lines.append("- 上限のない供給チェストに 1000 個以上たまっている（`set_bar` で上限を付け、余りは使う所へ回す）: "
                     + "、".join(f"{h['name']} {h['n']} {at(h['at'])}" for h in hoards))
    if floor := m.get("floor"):
        lines.append(f"- 床に落ちている物 {sum(g['n'] for g in floor.values())} 個（`clear` に `\"items\":true` を付けると、ロボットが拾う）: "
                     + "、".join(f"{k} {g['n']}（例 {at(g['at'])}）" for k, g in sorted(floor.items(), key=lambda kv: -kv[1]["n"])[:8]))
    if m.get("outside"):
        g = defaultdict(list)
        for n, x, y in m["outside"]:
            g[(round(x / 40) * 40, round(y / 40) * 40)].append(n)
        lines.append(f"- 壁の外にある設備 {len(m['outside'])} 個（基地のまわりだけ数える。タレット・電柱・ベルト・パイプ・線路は除く。壁で囲うか、中へ移す）: "
                     + "、".join(f"({k[0]}, {k[1]}) のあたり {len(v)} 個（{'・'.join(n for n, _ in Counter(v).most_common(3))}）"
                                 for k, v in sorted(g.items(), key=lambda kv: -len(kv[1]))[:8]))
    ends = m.get("wall_ends") or []
    if ends:
        lines.append(f"- 壁の端 {len(ends)} か所（壁が途切れている所。門・水辺・建物でふさがっていなければ穴）: "
                     + "、".join(at(p) for p in ends[:20]) + ("、…" if len(ends) > 20 else ""))
    # ベルトの終わりのすぐ先（2〜3 マス）に別のベルトがあれば、つなぎ忘れの疑い
    DIRS = {0: (0, -1), 4: (1, 0), 8: (0, 1), 12: (-1, 0)}
    at_tile = {(int(b["position"][0] // 1), int(b["position"][1] // 1)) for b in m["belts"]}
    gaps = []
    for b in m["belts"]:
        if b["type"] != "transport-belt" or b["outputs"] or b["direction"] not in DIRS:
            continue
        dx, dy = DIRS[b["direction"]]
        x, y = int(b["position"][0] // 1), int(b["position"][1] // 1)
        if (x + dx, y + dy) not in at_tile and any((x + dx * k, y + dy * k) in at_tile for k in (2, 3)):
            gaps.append(b)
    if gaps:
        lines.append(f"- ベルトが途切れている疑い {len(gaps)} か所（終わりの 2〜3 マス先に別のベルトがある）: "
                     + "、".join(at(b["position"]) for b in gaps[:15]))
    if m.get("wasted"):
        lines.append(f"- 速いのに意味のないベルト {len(m['wasted'])} か所（入る量が、1 つ遅いベルトでも足りる。先に入る側を増やすか、外して別の所で使う。急がない）: "
                     + "、".join(wasted_text(w) for w in m["wasted"][:6]))
    if m.get("narrow"):
        lines.append(f"- 速い線の途中の遅いベルト {len(m['narrow'])} か所（ここで流れが細る。速い物に替える）: "
                     + "、".join(f"{w['name']} {w['at']}（1 分 {w['carry']} 個まで）" for w in m["narrow"][:10]))
    # 地下ベルトの入り口へ横から流し込むと、トンネル側の半分の車線には乗らず、物が入り口の手前で止まる（第 18 話）
    ug_in = {(int(b["position"][0] // 1), int(b["position"][1] // 1)): b for b in m["belts"] if b.get("ug") == "input"}
    side = []
    for b in m["belts"]:
        if b["type"] != "transport-belt" or b["direction"] not in DIRS:
            continue
        dx, dy = DIRS[b["direction"]]
        u = ug_in.get((int(b["position"][0] // 1) + dx, int(b["position"][1] // 1) + dy))
        if u and u["direction"] % 8 != b["direction"] % 8:
            side.append(b)
    if side:
        lines.append(f"- 地下ベルトの入り口に横から流し込んでいる {len(side)} か所（半分の車線しか入らない。真後ろからまっすぐ入れる）: "
                     + "、".join(at(b["position"]) for b in side[:15]))
    mixes = lane_mixes(m)
    if mixes:
        lines.append(f"- 2 種類以上が来る車線 {len(mixes)} か所（混ざり始める所。今は乗っていなくても、つながりから来うる物。"
                     "1 車線 1 種類に組み替える。T 字・十字で合流させる）:")
        for l, its in mixes[:10]:
            lines.append(f"  - {lane_label(l)}: "
                         + "、".join(f"{it}（{'・'.join(sorted(org))}）" for it, org in sorted(its.items())))
    bare = m.get("bare_walls") or []
    if bare:
        spots = Counter((round(p[0] / 16) * 16, round(p[1] / 16) * 16) for p in bare)
        lines.append(f"- タレットの射程（18 マス）が届いていない壁 {len(bare)} 枚。あたり: "
                     + "、".join(f"({x}, {y}) {n} 枚" for (x, y), n in spots.most_common(15))
                     + "（壁の内側 2〜3 マスにタレットを足す）")
    ground = [e for e in ents if (e["type"] == "mining-drill" and not e.get("drop"))
              or (e["type"] == "inserter" and (not e.get("drop") or not e.get("pickup")))]
    if ground:
        lines.append(f"- 地面に落とす・地面から取る掘削機とインサーター {len(ground)} 台（置き場所か向きの間違い。直すか外す）: "
                     + "、".join(f"{e['name']} {at(e['position'])}" for e in ground[:15]))
    touched = {(round(e["position"][0] * 2), round(e["position"][1] * 2)) for e in ents if e["type"] == "inserter"}
    long_arms = {(round(e["position"][0] * 2), round(e["position"][1] * 2)) for e in ents if e["name"] == "long-handed-inserter"}
    def near_ins(p):
        return any((round(p[0] * 2) + dx, round(p[1] * 2) + dy) in long_arms for dx, dy in ((4, 0), (-4, 0), (0, 4), (0, -4))) or any((round(p[0] * 2) + dx, round(p[1] * 2) + dy) in touched for dx, dy in ((2, 0), (-2, 0), (0, 2), (0, -2)))
    idle_box = [e for e in by_type["container"] if not e.get("contents") and not near_ins(e["position"])]
    if idle_box:
        lines.append(f"- 空で、インサーターもつながっていない箱 {len(idle_box)} 個（使っていないなら拾う）: "
                     + "、".join(f"{e['name']} {at(e['position'])}" for e in idle_box[:15]))
    hand = m.get("hand_turrets") or []
    if hand:
        spots = Counter((round(p[0] / 32) * 32, round(p[1] / 32) * 32) for p in hand)
        lines.append(f"- インサーターで弾が届いていない（手で入れる）タレット {len(hand)} 台。あたり: "
                     + "、".join(f"({x}, {y}) {n} 台" for (x, y), n in spots.most_common(10))
                     + "（弾のベルトを引いてインサーターで入れる）")
    low = sorted(m.get("low_turrets") or [], key=lambda t: t["ammo"])
    if low:
        lines.append(f"- 弾倉が 5 個より少ないタレット {len(low)} 台（遠出の前に足す）: "
                     + "、".join(f"{at(t['position'])} {t['ammo']} 個" for t in low[:30]) + ("、…" if len(low) > 30 else ""))
    dry = dry_turrets(m)
    if dry:
        lines.append(f"- インサーターはあるのに、つながりの先に弾の元がないタレット {len(dry)} 台（弾のベルトの途切れ・別の物の車線から取っている）: "
                     + "、".join(f"{at(t['position'])}" for t in dry[:15]) + "（`act.py trace x,y` でたどる）")
    lost = m.get("lost") or []
    if lost:
        def lost_one(l):
            extra = "、".join(x for x in (l.get("direction"), l.get("recipe") and f"レシピ {l['recipe']}",
                                          l.get("filter") and f"フィルター {l['filter']}") if x)
            return f"{l['name']} {at(l['position'])}" + (f"（{extra}）" if extra else "")
        lines.append(f"- 壊されたまま置き直していない建物 {len(lost)} 個: " + "、".join(lost_one(l) for l in lost[:40])
                     + ("、…" if len(lost) > 40 else ""))
    steel = [e for e in by_type["furnace"] if e.get("recipe") == "steel-plate"]
    if steel:
        lines.append("- 鋼を焼いているかまど: " + "、".join(at(e["position"]) for e in steel)
                     + "（鋼の作業場でないなら、燃料のインサーターが鉄板を入れている）")

    lines += ["", "## 敵（キャラクターから 200 マス以内の表示済みの範囲と、今レーダーに映っている範囲）", ""]
    groups = sorted(m.get("enemies") or [], key=lambda g: -g["count"])
    lines += [f"- 群れ {at(g['position'])}: {g['count']} 匹（{items(g['names'])}）" for g in groups[:20]] or ["- 動いている敵はいない"]
    if len(groups) > 20:
        lines.append(f"- ほか {len(groups) - 20} 群れ（小さい群れ）")
    nests = defaultdict(Counter)
    for n in m.get("nests") or []:
        nests[(round(n["position"][0] / 32), round(n["position"][1] / 32))][n["name"]] += 1
    for k, c in sorted(nests.items()):
        lines.append(f"- 巣 ({k[0] * 32}, {k[1] * 32}) あたり: {items(dict(c))}")

    lines += ["", "## 採掘機", ""]
    drills = sorted(by_type["mining-drill"], key=lambda e: (e.get("mining") or "", e["position"][0], e["position"][1]))
    for e in drills:
        lines.append(f"- {e['name']} {at(e['position'])} {DIRS.get(e['direction'], e['direction'])}向き: "
                     f"{e.get('mining')} → {e.get('drop') or '地面'}"
                     + (f"、燃料 {items(e['fuel'])}" if "fuel" in e else "") + f"、{e.get('status')}")

    lines += ["", "## かまど", ""]
    for e in sorted(by_type["furnace"], key=lambda e: (e["position"][0], e["position"][1])):
        lines.append(f"- {e['name']} {at(e['position'])}: 投入 {items(e.get('source', {}))}、"
                     f"出力 {items(e.get('output', {}))}、燃料 {items(e.get('fuel', {}))}、{e.get('status')}")

    for typ, title in (("assembling-machine", "組立機"), ("lab", "研究所"), ("container", "箱")):
        lines += ["", f"## {title}", ""]
        for e in sorted(by_type[typ], key=lambda e: (e["position"][0], e["position"][1])):
            extra = f"レシピ {e.get('recipe')}、出力 {items(e.get('output', {}))}" if typ == "assembling-machine" \
                else f"中身 {items(e.get('contents', {}))}"
            lines.append(f"- {e['name']} {at(e['position'])}: {extra}" + (f"、{e['status']}" if e.get("status") else ""))
        if not by_type[typ]:
            lines.append("- なし")

    lines += ["", "## 発電", ""]
    for nw in sorted(m.get("power") or [], key=lambda n: -n["cap"]):
        cap, now = nw["cap"] / 1e6, nw["now"] / 1e6
        kind = "、".join(k for k in ((f"発電機 {nw['gens']} 台" + (f"（うち {nw['dry']} 台は蒸気が来ていない。出せる量に数えていない）" if nw.get("dry") else "") if nw["gens"] else ""), (f"太陽光 {nw['solar']} 枚" if nw["solar"] else "")) if k)
        load = f"（{now / cap * 100:.0f}%）" if cap > 0 else ""
        lines.append(f"- 電力網 {at(nw['at'])} のあたり: 今の発電 {now:.1f}MW / 出せる量 {cap:.1f}MW{load}、{kind}"
                     + ("。太陽光は夜に 0 になる" if nw["solar"] and not nw["gens"] else ""))
    if m.get("boilers_no_fuel"):
        lines.append(f"- 石炭切れのボイラー {len(m['boilers_no_fuel'])} 台: " + "、".join(at(p) for p in m["boilers_no_fuel"][:10]))
    power = [e for t in ("offshore-pump", "boiler", "generator") for e in by_type[t]]
    lines += [f"- {e['name']} {at(e['position'])}: {e.get('status')}"
              + (f"、燃料 {items(e['fuel'])}" if "fuel" in e else "") for e in power] or ["- なし"]

    lines += ["", "## インサーター（つかむ所 → 置く所）", ""]
    ins = Counter()
    for e in by_type["inserter"]:
        ins[(e["name"], e.get("pickup") or "地面", e.get("drop") or "地面")] += 1
    lines += [f"- {n}: {p} → {d} が {c} 個" for (n, p, d), c in sorted(ins.items())] or ["- なし"]
    for e in sorted(by_type["inserter"], key=lambda e: (e["position"][0], e["position"][1])):
        lines.append(f"  - {at(e['position'])} {e.get('pickup') or '地面'} → {e.get('drop') or '地面'}"
                     + (f"、{e['status']}" if e.get("status") not in (None, "working", "waiting_for_source_items") else ""))

    lines += ["", "## ベルト", ""]
    for path in belt_paths(m["belts"]):
        carried = Counter()
        for b in path:
            carried.update(b["items"])
        lines.append(f"- {at(path[0]['position'])} → {at(path[-1]['position'])}（{len(path)} 本）: 載っている物 {items(dict(carried))}")
        for side, k in (("左", 0), ("右", 1)):
            lane = [b["lanes"][k] if isinstance(b.get("lanes"), list) and len(b["lanes"]) > k else {} for b in path]
            got = Counter()
            for t in lane:
                got.update(t)
            if not got:
                continue
            jam = lane_jam(lane)
            lines.append(f"  - {side}の車線: {items(dict(got))}" + (f"、終わりから {jam} 本が満杯（詰まり）" if jam else ""))
    if not m["belts"]:
        lines.append("- なし")

    others = sorted({e["name"] for t, es in by_type.items() if t not in (
        "mining-drill", "furnace", "assembling-machine", "lab", "container", "offshore-pump", "boiler", "generator",
        "inserter") for e in es})
    if others:
        lines += ["", "## その他", "", f"- {'、'.join(others)}"]

    lines += ["", "## 見つけている資源（マップに表示済みの範囲）", ""]
    far = []
    here = m["character"]["position"]
    for p in resource_patches(m["resources"]):
        x0, y0, x1, y1 = p["box"]
        if x1 < here[0] - 200 or x0 > here[0] + 200 or y1 < here[1] - 200 or y0 > here[1] + 200:
            far.append(p)
            continue
        lines.append(f"- {p['name']}: 中心 ({p['center'][0]:.0f}, {p['center'][1]:.0f})、範囲 x {x0:.0f}〜{x1:.0f}・y {y0:.0f}〜{y1:.0f}、"
                     f"{p['tiles']} マス" + ("" if p["free"] is None else f"（うち何も建っていないのは {p['free']} マス）") + f"、残り {p['amount']:,}")
    if far:
        lines += ["", "キャラクターから 200 マスより遠い物:", ""]
        for name in sorted({p["name"] for p in far}):
            lines.append(f"- {name}: " + "、".join(f"({p['center'][0]:.0f}, {p['center'][1]:.0f}) 残り {p['amount']:,}"
                                                    for p in far if p["name"] == name))
    lines.append("")
    lines.append("鉱床の中の空き具合は `python3 bot/act.py grid X1,Y1 X2,Y2` で文字の絵にして見られる。")
    return "\n".join(lines) + "\n"
