"""ベルトの道筋を、建物を避け、ふさがっている所は地下ベルトでくぐって探す。act.py belt_path から呼ぶ。"""
import heapq
import json
from pathlib import Path

LUA = Path(__file__).with_name("belt_grid.lua")
DIRS = {"north": (0, -1), "east": (1, 0), "south": (0, 1), "west": (-1, 0)}
BELTS = ["transport-belt", "fast-transport-belt", "express-transport-belt"]
TURN, DIVE, ORE = 0.4, 3, 2  # 曲がり・地下ベルト 1 組・鉱床の上を通る分の余計な重み


class NoPath(Exception):
    pass


class Blocked(NoPath):
    """始点と終点は空いているのに、つながる道がない"""


def fetch(r, params):
    code = LUA.read_text().replace("ARGS", "[==[" + json.dumps(params) + "]==]", 1)
    return json.loads(r.lua(code))


def trail(back, node):
    """ここまでの道が使った升と、地下ベルトの口（升と軸）"""
    mine, dives = set(), set()
    while True:
        for kind, x, y, d in [node] + back.get(node, [])[:-1]:
            mine.add((x, y))
            if kind != "belt":
                dives.add((x, y, DIRS[d][0] != 0))
        if node not in back:
            return mine, dives
        node = back[node][-1]


def search(grid, start, goals, from_dir=None, to_dir=None):
    """[(kind, x, y, 向き)] を返す。kind は belt・input・output。

    grid: blocked（置けない升）・ore・fed（既存のベルトが流れ込む升）・under（地下ベルトのある升 → 軸）・
    sealed（溶岩など、地下ベルトがくぐれない升）・reach
    """
    blocked, ore, fed, under, sealed = (grid[k] for k in ("blocked", "ore", "fed", "under", "sealed"))
    x0, y0, x1, y1 = grid["box"]
    goals = set(goals)

    def free(p):
        return x0 <= p[0] <= x1 and y0 <= p[1] <= y1 and p not in blocked

    def cost(p):
        return 1 + (ORE if p in ore else 0)

    def left(p):
        return min(abs(p[0] - g[0]) + abs(p[1] - g[1]) for g in goals)

    def done(p, d):
        return p in goals and (to_dir is None or d == to_dir)

    if not free(start):
        raise NoPath(f"始点 ({start[0] + 0.5:g}, {start[1] + 0.5:g}) がふさがっている")
    heap, best, back = [], {}, {}
    for d in [from_dir] if from_dir else DIRS:
        node = ("belt", *start, d)
        best[node] = 0
        heapq.heappush(heap, (left(start), 0, node))
    while heap:
        _, g, node = heapq.heappop(heap)
        if g > best[node]:
            continue
        kind, x, y, d = node
        if done((x, y), d):
            path = [node]
            while path[-1] in back:
                path += back[path[-1]]
            return path[::-1]
        dx, dy = DIRS[d]
        n = (x + dx, y + dy)
        steps = []
        mine, dives = trail(back, node)
        if free(n) and n not in fed and n not in mine:
            for d2, (ex, ey) in DIRS.items():
                if (ex, ey) != (-dx, -dy):
                    steps.append((cost(n) + (TURN if d2 != d else 0), ("belt", *n, d2), []))
            for k in range(2, grid["reach"] + 1):
                out = (n[0] + dx * k, n[1] + dy * k)
                # 間に同じ軸の地下ベルトがあると、そちらとつながってしまう
                if under.get((n[0] + dx * (k - 1), n[1] + dy * (k - 1))) == (dx != 0):
                    break
                if (n[0] + dx * (k - 1), n[1] + dy * (k - 1)) in sealed:
                    break
                if under.get(out) == (dx != 0):
                    break
                if (n[0] + dx * (k - 1), n[1] + dy * (k - 1), dx != 0) in dives or (*out, dx != 0) in dives:
                    break
                if free(out) and out not in fed and out not in mine:
                    steps.append((cost(n) + cost(out) + DIVE + k * 0.5, ("output", *out, d), [("input", *n, d)]))
        for c, nxt, via in steps:
            if g + c < best.get(nxt, 1e9):
                best[nxt] = g + c
                back[nxt] = via + [node]
                heapq.heappush(heap, (g + c + left(nxt[1:3]), g + c, nxt))
    reached = {n[1:3] for n in best}
    near = min(reached, key=left)
    raise Blocked(f"道筋が見つからない。始点から行けるのは {len(reached)} 升で、終点に一番近いのは ({near[0] + 0.5:g}, {near[1] + 0.5:g})。"
                  "そこから先をふさぐ物を grid で見て、どけるか、始点・終点を変える")


def tasks(path, belt, underground):
    out = []
    for kind, x, y, d in path:
        t = {"type": "place", "name": belt if kind == "belt" else underground, "position": [x + 0.5, y + 0.5], "direction": d}
        if kind != "belt":
            t["underground"] = kind
        out.append(t)
    return out


def tile(p):
    return int(p[0] // 1), int(p[1] // 1)


def run(r, start, goal, from_dir=None, to_dir=None, belt="transport-belt", margin=20):
    """(道筋, task の列, 注意書き) を返す。地下が短くて通れない時は、作れる中で長くくぐれる地下ベルトを試す"""
    s, g = tile(start), tile(goal)
    failed = None
    for kind in [belt] + [b for b in BELTS[BELTS.index(belt) + 1:]]:
        raw = fetch(r, {"from": start, "to": goal, "belt": kind, "margin": margin})
        if raw.get("error"):
            raise NoPath(raw["error"])
        if failed and not raw["enabled"]:
            break

        def pairs(k):
            return {(a[0], a[1]) for a in raw[k] or []}

        grid = {"blocked": pairs("blocked"), "ore": pairs("ore"), "fed": pairs("fed"), "sealed": pairs("sealed"), "reach": raw["reach"], "box": raw["box"],
                "under": {(a[0], a[1]): a[2] == 1 for a in raw["under"] or []}}
        grid["fed"].discard(s)
        if g in grid["blocked"]:
            raise NoPath(f"終点 ({g[0] + 0.5:g}, {g[1] + 0.5:g}) がふさがっている（{raw.get('at_goal') or '木・水・崖など'}）。"
                         "つなぎたい相手の手前の空いた升を指す")
        try:
            path = search(grid, s, [g], from_dir, to_dir)
        except Blocked as e:
            failed = e
            continue
        return path, tasks(path, belt, raw["underground"]), f"長くくぐるため、地下だけ {raw['underground']} を使う" if failed else None
    raise failed
