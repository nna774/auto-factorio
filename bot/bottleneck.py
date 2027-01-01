"""目標の品（か研究所）から材料をさかのぼり、詰まっている所を出す。act.py bottleneck から呼ぶ。

設備の状態は bot.lua の tally_machines が数えた直近 2〜4 分の割合で見る。車線のつながりは factory_map と同じ物を使う。
"""
import json
import math
from collections import Counter, defaultdict
from pathlib import Path

import factory_map
from factory_map import STATUS_JA, at, passes

LUA = Path(__file__).with_name("machines.lua")
WORK = {"working", "low_power"}
WAIT = {"item_ingredient_shortage", "fluid_ingredient_shortage", "no_ingredients", "no_input_fluid",
        "missing_science_packs"}
FULL = {"full_output", "waiting_for_space_in_destination"}
SITE_GAP = 12  # 同じ物を作る設備がこのマス数より離れていたら、別の場所として扱う
LANE_FULL = 4  # ベルト 1 マスの 1 車線に載る数
STOCK = 200  # 箱にこれだけあれば、足りないのは物でなく運ぶ力とみなす
CHESTS = {"container", "logistic-container", "cargo-wagon"}
MAX_DEPTH = 6


def fetch(r):
    return json.loads(r.lua(LUA.read_text()))


def aslist(x):
    # Lua の空テーブルは JSON で {} になる
    return list(x.values()) if isinstance(x, dict) else x or []


class Plant:
    def __init__(self, m, d):
        self.lanes, self.came, edges = factory_map.lane_came(m)
        self.ents = {tuple(e["position"]): e for e in m["entities"]}
        self.machines = {tuple(x["position"]): x for x in aslist(d["machines"])}
        self.recipes = d["recipes"] or {}
        self.flow = d["flow"] or {}
        self.research = d.get("research")
        for x in self.machines.values():
            x["makes"] = {p["name"]: p["amount"] * x.get("speed", 0) for p in
                          aslist(x.get("products") or self.recipes.get(x.get("recipe"), {}).get("products"))}
            # ドラム缶から出すだけで、液体の元ではない
            if (x.get("recipe") or "").startswith("empty-"):
                x["makes"] = {}
            x["share"] = self.shares(x)
        self.preds = defaultdict(list)
        for a, outs in edges.items():
            for b, flt in outs:
                self.preds[b].append((a, flt))
        self.into_ent, self.into_lane = defaultdict(list), defaultdict(list)
        for l in m.get("links") or []:
            if l.get("to_ent"):
                self.into_ent[tuple(l["to_ent"])].append(l)
            if l.get("to_lane"):
                self.into_lane[l["to_lane"]].append(l)

    @staticmethod
    def shares(x):
        seen = x["seen"] if isinstance(x["seen"], dict) and x["seen"] else {x["status"]: 1}
        n = sum(seen.values())
        return {k: v / n for k, v in seen.items()}

    def needs(self, x):
        """その設備の材料 [(品, 1 回に要る数, 液体か)]"""
        if x["type"] == "lab":
            packs = aslist(self.research["packs"]) if self.research else []
            return [(p["name"], 1, False) for p in packs]
        return [(i["name"], i["amount"], i["type"] == "fluid")
                for i in aslist(self.recipes.get(x.get("recipe"), {}).get("ingredients"))]

    def makers(self, item):
        return [p for p, x in self.machines.items() if item in x["makes"]]

    def sites(self, points):
        """近い物どうしをまとめる。大きい順"""
        left, out = set(points), []
        while left:
            todo, group = [left.pop()], []
            while todo:
                p = todo.pop()
                group.append(p)
                near = {q for q in left if max(abs(p[0] - q[0]), abs(p[1] - q[1])) <= SITE_GAP}
                left -= near
                todo += near
            out.append(sorted(group))
        return sorted(out, key=lambda g: (-len(g), g))

    def feeders(self, p, item):
        """その建物へ item を入れうるインサーター"""
        out = []
        for l in self.into_ent[p]:
            if l.get("filter") and item not in l["filter"]:
                continue
            lanes = [f for f in l.get("from_lanes") or [] if item in self.came.get(f, {})]
            src = tuple(l["from_ent"]) if l.get("from_ent") else None
            if lanes or src and self.holds(src, item) or item in (l.get("items") or []):
                out.append((l, lanes, src))
        return out

    def holds(self, p, item):
        x, e = self.machines.get(p), self.ents.get(p, {})
        if x and x["type"] != "lab":
            return item in x["makes"]
        return bool(x) or e.get("type") in CHESTS

    def sources(self, points, item):
        """item の作り手・箱・通ってくる車線"""
        makers, chests, lanes, seen = set(), set(), set(), set()
        todo = [("ent", p) for p in points]
        while todo:
            kind, k = todo.pop()
            if (kind, k) in seen:
                continue
            seen.add((kind, k))
            if kind == "ent":
                for l, fl, src in self.feeders(k, item):
                    todo += [("lane", f) for f in fl]
                    if l["kind"] == "mining-drill":
                        makers.add(tuple(l["position"]))
                    elif src:
                        todo.append(("from", src))
                continue
            if kind == "from":
                x = self.machines.get(k)
                if x and x["type"] != "lab":
                    makers.add(k)
                else:
                    if not x:
                        chests.add(k)
                    todo.append(("ent", k))
                continue
            lanes.add(k)
            todo += [("lane", a) for a, flt in self.preds[k] if passes(flt, item) and item in self.came.get(a, {})]
            for l in self.into_lane[k]:
                if l.get("filter") and item not in l["filter"]:
                    continue
                if l["kind"] == "mining-drill":
                    if item in (l.get("items") or []):
                        makers.add(tuple(l["position"]))
                elif l.get("from_ent") and self.holds(tuple(l["from_ent"]), item):
                    todo.append(("from", tuple(l["from_ent"])))
        return {p for p in makers if p in self.machines}, chests, lanes

    def stock(self, chests, item):
        return sum((self.ents[c].get("contents") or {}).get(item, 0) for c in chests
                   if isinstance(self.ents[c].get("contents"), dict))

    def total(self, points, statuses):
        return sum(sum(v for k, v in self.machines[p]["share"].items() if k in statuses) for p in points) / len(points)

    def starving(self, points):
        """今、材料待ちの設備と、足りない品ごとの設備"""
        lack = defaultdict(list)
        for p in points:
            x = self.machines[p]
            if x["status"] not in WAIT:
                continue
            have = x["have"] if isinstance(x["have"], dict) else {}
            for name, n, _ in self.needs(x):
                if have.get(name, 0) < n:
                    lack[name].append(p)
        return lack


def per_min(v):
    return f"{v:.0f}" if v >= 10 else f"{v:.1f}"


def middle(points):
    return at([round(sum(p[i] for p in points) / len(points)) for i in (0, 1)])


def state_text(plant, points):
    sums = Counter()
    for p in points:
        for k, v in plant.machines[p]["share"].items():
            sums["材料待ち" if k in WAIT else STATUS_JA.get(k, k)] += v / len(points)
    return "・".join(f"{k} {v:.0%}" for k, v in sums.most_common(4) if v >= 0.03)


def rivals(plant, item, who, fluid):
    """その品を使っている設備を、使う量の多い順に。足りない時に、横取りしている相手を探すため"""
    lanes = set() if fluid else plant.sources(who, item)[2]
    use = defaultdict(lambda: [0.0, [], False])
    for p, x in plant.machines.items():
        n = next((n for name, n, _ in plant.needs(x) if name == item), 0)
        if not n or x["type"] == "lab":
            continue
        row = use[x["recipe"]]
        row[0] += n * x.get("speed", 0) * plant.total([p], WORK)
        row[1].append(p)
        if lanes and any(f in lanes for _, fl, _ in plant.feeders(p, item) for f in fl):
            row[2] = True
    top = sorted(use.items(), key=lambda kv: (-kv[1][2], -kv[1][0]))
    return "、".join(f"{k} {per_min(v[0])}/分{'（同じベルト）' if v[2] else ''} {at(v[1][0])}" for k, v in top[:4] if v[0] > 0)


def lane_cap(lane):
    return lane["speed"] * LANE_FULL * 3600


def delivery(plant, item, starving):
    """作り手か箱に余っているのに届かない時の、薄くなり始める所"""
    todo, seen, dense = [], set(), []
    for p in starving:
        for l, lanes, src in plant.feeders(p, item):
            if any(item in plant.lanes[f]["items"] for f in lanes):
                return f"目の前の車線に {item} は来ている。入れるインサーター {at(l['position'])} が遅いか、ほかの材料を掴んだまま止まっている"
            if src and plant.machines.get(src, {}).get("type") == "lab":
                return f"研究所から研究所へ渡している {at(src)}→{at(p)}。奥まで届いていない。列の途中にもベルトからの入口を作る"
            todo += [(f, f) for f in lanes]
    while todo:
        cur, prev = todo.pop(0)
        if cur in seen:
            continue
        seen.add(cur)
        lane = plant.lanes[cur]
        if lane["n"] >= LANE_FULL and item in lane["items"]:
            dense.append((lane, plant.lanes[prev]))
            continue
        todo += [(a, cur) for a, flt in plant.preds[cur] if passes(flt, item) and item in plant.came.get(a, {})]
    if not dense:
        return "作り手か箱から出した先のベルトが薄い。取り出すインサーターの数か速さが足りない"
    out = []
    for lane, after in dense[:2]:
        unit, i = lane["id"].split(":")
        other = plant.lanes.get(f"{unit}:{3 - int(i)}") if i in "12" else None
        half = "。片側の車線しか使っていないので、反対の車線にも載せると倍になる" if other and item not in other["items"] else ""
        out.append(f"{at(lane['position'])} まで詰まっていて、その先 {at(after['position'])} で薄くなる。"
                   f"ここの上限は 1 車線 {per_min(lane_cap(lane))}/分{half}")
    return "。".join(out)


def thin_arms(plant, item, who):
    """すぐ手前に物が詰まっているのに待っている時の、細い受け渡しのインサーター"""
    out, seen, todo = {}, set(), list(who)
    while todo:
        p = todo.pop()
        if p in seen:
            continue
        seen.add(p)
        for l, lanes, src in plant.feeders(p, item):
            x = plant.machines.get(src) if src else None
            if x and x["type"] == "lab":
                have = x["have"] if isinstance(x["have"], dict) else {}
                if have.get(item, 0) >= 2:
                    out[tuple(l["position"])] = f"研究所 {at(src)} が持っている"
                else:
                    todo.append(src)
            full = [plant.lanes[f] for f in lanes if plant.lanes[f]["n"] >= LANE_FULL and item in plant.lanes[f]["items"]]
            if full:
                mixed = "。ほかの品も混ざる車線なので、先頭が別の品で止まっていないかも見る" if len(full[0]["items"]) > 1 else ""
                out[tuple(l["position"])] = f"手前のベルト {at(full[0]['position'])} は詰まっている{mixed}"
    return out


def explain(plant, item, points, depth, out, seen):
    """1 か所の状態と、止まっている理由。材料待ちなら上流へ進む"""
    pad = "  " * depth
    kind = Counter(plant.machines[p]["name"] for p in points).most_common(1)[0][0]
    head = f"{pad}- {item} {middle(points)} 付近の {kind} {len(points)} 台: "
    if plant.machines[points[0]]["type"] != "lab":
        cap = sum(plant.machines[p]["makes"][item] for p in points)
        real = sum(plant.machines[p]["makes"][item] * plant.total([p], WORK) for p in points)
        head += f"実際 約{per_min(real)}/分、全部動けば {per_min(cap)}/分。"
    out.append(head + state_text(plant, points))
    key = (item, points[0])
    if key in seen:
        out.append(f"{pad}  （上で見た）")
        return
    seen.add(key)
    wait, full, work = (plant.total(points, s) for s in (WAIT, FULL, WORK))
    lack = plant.starving(points)
    if wait >= 0.15 and lack:
        worst = max(len(v) for v in lack.values())
        fluids = {n for p in points for n, _, is_fluid in plant.needs(plant.machines[p]) if is_fluid}
        for name, who in sorted(lack.items(), key=lambda kv: -len(kv[1])):
            if len(who) >= worst / 3:
                supply(plant, name, who, name in fluids, depth + 1, out, seen)
    elif wait >= 0.15:
        out.append(f"{pad}  今は足りているが、{wait:.0%} の間は材料待ちだった。時間を少し進めてからもう一度見る")
    elif full >= 0.15:
        many = len(plant.machines[points[0]]["makes"]) > 1
        out.append(f"{pad}  => 余っている（下流が使いきれない）" if not many else
                   f"{pad}  => 産物のどれかが余って止まっている。どれかは fluid で見る")
    elif work >= 0.8:
        out.append(f"{pad}  => " + ("研究所はほぼ動いている" if plant.machines[points[0]]["type"] == "lab" else
                                    "【作る台数が足りない】ほぼ全部動いている。同じ機械を横に足す（スピードモジュールで済ませない）"))


def supply(plant, item, who, fluid, depth, out, seen):
    pad = "  " * depth
    if fluid:
        makers, chests = set(plant.makers(item)), set()
    else:
        makers, chests, _ = plant.sources(who, item)
    stock = plant.stock(chests, item)
    out.append(f"{pad}足りない: {item}（待っている {len(who)} 台。例 {at(who[0])}）" + (f"、途中の箱に {stock}" if stock else ""))
    takers = rivals(plant, item, who, fluid)
    if takers:
        out.append(f"{pad}  使っている相手: {takers}")
    if not fluid and (arms := thin_arms(plant, item, who)):
        out.append(f"{pad}  => 【受け渡しが細い】物はすぐ手前まで来ている。インサーターを速くするか足す: "
                   + "、".join(f"{at(p)}（{why}）" for p, why in list(arms.items())[:3]) + (f" ほか {len(arms) - 3} か所" if len(arms) > 3 else ""))
    if not makers and not chests:
        out.append(f"{pad}  => 【つながっていない】{item} の元が見つからない。手で入れているか、途中が切れている")
        return
    full = plant.total(makers, FULL) if makers else 0
    if stock >= STOCK or full >= 0.15:
        why = f"途中の箱に {stock} 個ある" if stock >= STOCK else f"作り手は{full:.0%} の間、出口が一杯"
        how = "管のつながりを fluid で見る" if fluid else delivery(plant, item, who)
        out.append(f"{pad}  => 【届いていない】{why}。{how}")
        return
    if not makers:
        out.append(f"{pad}  => 【材料が足りない】箱 {at(min(chests))} が空に近い。箱へ運ぶ側（列車なら trains）を見る")
        return
    if depth >= MAX_DEPTH * 2:
        return
    sites = plant.sites(makers)
    for g in sites[:3]:
        explain(plant, item, g, depth + 1, out, seen)
    if len(sites) > 3:
        out.append(f"{pad}  （ほか {len(sites) - 3} か所）")


def plan(plant, item, want):
    """want/分 作るのに要る量と台数を、材料まで逆算する"""
    need, order = defaultdict(float), []

    def recipe_for(name):
        used = Counter(x["recipe"] for x in plant.machines.values() if x.get("recipe") and name in x["makes"])
        return used.most_common(1)[0][0] if used else None

    def walk(name, n, path):
        need[name] += n
        if name not in order:
            order.append(name)
        rc = plant.recipes.get(recipe_for(name) or "")
        if not rc or name in path:
            return
        made = next(p["amount"] for p in aslist(rc["products"]) if p["name"] == name)
        for i in aslist(rc["ingredients"]):
            walk(i["name"], n / made * i["amount"], path | {name})

    walk(item, want, frozenset())
    out = [f"{item} を 1 分 {want:g} 個作るのに要る量（ほかの使い道の分は入っていない）"]
    for name in order:
        who = [plant.machines[p] for p in plant.makers(name)]
        flow = (plant.flow.get(name) or {}).get("input", 0)
        line = f"- {name}: 要る {per_min(need[name])}/分、今 {per_min(flow)}/分"
        if who:
            cap = sum(x["makes"][name] for x in who)
            n = math.ceil(need[name] / (cap / len(who)) - 1e-6)
            line += f"、{len(who)} 台で上限 {per_min(cap)}/分 → {n} 台要る" + ("（足りない）" if n > len(who) else "")
        else:
            line += "、作っている設備がない"
        out.append(line)
    return out


def report(r, item=None, want=None):
    plant = Plant(factory_map.fetch(r), fetch(r))
    out, seen = [], set()
    labs = [p for p, x in plant.machines.items() if x["type"] == "lab"]
    packs = {}
    if plant.research and labs:
        packs = {p["name"]: p["amount"] * plant.research["speed"] * len(labs) for p in aslist(plant.research["packs"])}
    if not any(x["seen"] for x in plant.machines.values()):
        out.append("（状態の記録がまだない。今の一瞬の状態で見ている。ゲームを 2 分ほど進めると確かになる）")
    if item in (None, "research"):
        if not packs:
            return "研究をしていない（research で列を見る）"
        out.append(f"# 研究 {plant.research['name']}。研究所 {len(labs)} 台を全部動かすには 1 分に: "
                   + "、".join(f"{k} {per_min(v)}（今 {per_min((plant.flow.get(k) or {}).get('input', 0))}）" for k, v in packs.items()))
        explain(plant, "研究所", labs, 0, out, seen)
        return "\n".join(out)
    makers = plant.makers(item)
    if not makers:
        return f"{item} を作っている設備がない（recipe {item} で材料を見る）"
    flow = plant.flow.get(item) or {}
    out.append(f"# {item}: 直近 10 分は 1 分に 作る {per_min(flow.get('input', 0))} / 使う {per_min(flow.get('output', 0))}"
               + (f"。研究所を全部動かすには {per_min(packs[item])}" if item in packs else ""))
    for g in plant.sites(makers):
        explain(plant, item, g, 0, out, seen)
    if want or item in packs:
        out += [""] + plan(plant, item, want or packs[item])
    return "\n".join(out)
