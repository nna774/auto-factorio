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


def fetch(r):
    out = r.lua(LUA.read_text())
    try:
        return json.loads(out)
    except json.JSONDecodeError:
        raise SystemExit(f"地図を取れなかった（キャラクターが死んでいないか確かめる）: {out.strip()[:200]}")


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
                            "free": sum(g.get("free", 0) for g in group),
                            "box": (min(g.get("x0", 0) for g in group), min(g.get("y0", 0) for g in group),
                                    max(g.get("x1", 0) for g in group), max(g.get("y1", 0) for g in group)),
                            "center": (sum(g["sx"] for g in group) / tiles, sum(g["sy"] for g in group) / tiles)})
    return sorted(patches, key=lambda p: (p["name"], -p["amount"]))


DIR_NAME = {0: "北", 4: "東", 8: "南", 12: "西"}
SRC_NAME = {"mining-drill": "掘削機", "inserter": "インサーター"}


def lane_mixes(m):
    """車線ごとに「上流から来うる物」を出し、2 種類以上が来る車線の頭（混ざり始める所）を返す。
    今乗っている物でなく、掘削機・インサーターとベルトのつながりから見るので、物が流れる前に分かる。"""
    lanes = {l["id"]: l for l in m.get("lanes") or []}
    edges = defaultdict(list)  # 車線 → [(次の車線, 通す物の絞り込み)]
    for l in lanes.values():
        for o in l["outs"]:
            if o in lanes:
                edges[l["id"]].append((o, None))
    came = defaultdict(lambda: defaultdict(set))  # 車線 → 物 → 元（最大 3 つ）
    work = []
    for src in m.get("lane_sources") or []:
        to = src["to"]
        if to not in lanes:
            continue
        flt = set(src["filter"]) if src.get("filter") else None
        if src.get("from"):
            for f in src["from"]:
                if f in lanes:
                    edges[f].append((to, flt))
            continue
        for it in src.get("items") or []:
            if flt is None or it in flt:
                came[to][it].add(f"{SRC_NAME.get(src['kind'], src['kind'])} {at(src['position'])}")
                work.append(to)
    while work:
        lid = work.pop()
        for nxt, flt in edges[lid]:
            changed = False
            for it, org in list(came[lid].items()):
                if flt is not None and it not in flt:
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
    weak = sum(e["status"] in ("low_power", "no_power") for e in trouble)
    if weak >= 5:
        lines.append(f"- 電気が足りない・来ていない設備が {weak} 台。発電（ボイラー・蒸気機関）が足りているか、電柱がつながっているか見る")
    # 同じ名前・同じ状態が並ぶ時は 1 行にまとめる（全部並べると長く、読むたびにトークンを食う）
    groups = defaultdict(list)
    for e in trouble:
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
    def near_ins(p):
        return any((round(p[0] * 2) + dx, round(p[1] * 2) + dy) in touched for dx, dy in ((2, 0), (-2, 0), (0, 2), (0, -2)))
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

    lines += ["", "## 見つけている資源（マップに表示済みの範囲、キャラクターから 200 マス以内）", ""]
    for p in resource_patches(m["resources"]):
        x0, y0, x1, y1 = p["box"]
        lines.append(f"- {p['name']}: 中心 ({p['center'][0]:.0f}, {p['center'][1]:.0f})、範囲 x {x0:.0f}〜{x1:.0f}・y {y0:.0f}〜{y1:.0f}、"
                     f"{p['tiles']} マス（うち何も建っていないのは {p['free']} マス）、残り {p['amount']:,}")
    lines.append("")
    lines.append("鉱床の中の空き具合は `python3 bot/act.py grid X1,Y1 X2,Y2` で文字の絵にして見られる。")
    return "\n".join(lines) + "\n"
