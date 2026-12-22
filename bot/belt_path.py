"""ベルトの道筋を、建物を避け、ふさがっている所は地下ベルトでくぐって探す。act.py belt_path から呼ぶ。"""
import heapq
import json
from pathlib import Path

LUA = Path(__file__).with_name("belt_grid.lua")
DIRS = {"north": (0, -1), "east": (1, 0), "south": (0, 1), "west": (-1, 0)}
TURN, DIVE, ORE = 0.4, 3, 2  # 曲がり・地下ベルト 1 組・鉱床の上を通る分の余計な重み


class NoPath(Exception):
    pass


def fetch(r, params):
    code = LUA.read_text().replace("ARGS", "[==[" + json.dumps(params) + "]==]", 1)
    return json.loads(r.lua(code))


def search(grid, start, goals, from_dir=None, to_dir=None):
    """[(kind, x, y, 向き)] を返す。kind は belt・input・output。

    grid: blocked（置けない升）・ore・fed（既存のベルトが流れ込む升）・under（地下ベルトのある升 → 軸）・reach
    """
    blocked, ore, fed, under = (grid[k] for k in ("blocked", "ore", "fed", "under"))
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
        if free(n) and n not in fed:
            for d2, (ex, ey) in DIRS.items():
                if (ex, ey) != (-dx, -dy):
                    steps.append((cost(n) + (TURN if d2 != d else 0), ("belt", *n, d2), []))
            for k in range(2, grid["reach"] + 1):
                out = (n[0] + dx * k, n[1] + dy * k)
                # 間に同じ軸の地下ベルトがあると、そちらとつながってしまう
                if under.get((n[0] + dx * (k - 1), n[1] + dy * (k - 1))) == (dx != 0):
                    break
                if under.get(out) == (dx != 0):
                    break
                if free(out) and out not in fed:
                    steps.append((cost(n) + cost(out) + DIVE + k * 0.5, ("output", *out, d), [("input", *n, d)]))
        for c, nxt, via in steps:
            if g + c < best.get(nxt, 1e9):
                best[nxt] = g + c
                back[nxt] = via + [node]
                heapq.heappush(heap, (g + c + left(nxt[1:3]), g + c, nxt))
    raise NoPath("道筋が見つからない。--margin を広げるか、始点・終点・向きを見直す")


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
    """(道筋, task の列) を返す"""
    raw = fetch(r, {"from": start, "to": goal, "belt": belt, "margin": margin})
    if raw.get("error"):
        raise NoPath(raw["error"])

    def pairs(k):
        return {(a[0], a[1]) for a in raw[k] or []}

    grid = {"blocked": pairs("blocked"), "ore": pairs("ore"), "fed": pairs("fed"), "reach": raw["reach"], "box": raw["box"],
            "under": {(a[0], a[1]): a[2] == 1 for a in raw["under"] or []}}
    s, g = tile(start), tile(goal)
    grid["fed"].discard(s)
    if g in grid["blocked"]:
        raise NoPath(f"終点 ({g[0] + 0.5:g}, {g[1] + 0.5:g}) がふさがっている（{raw.get('at_goal') or '木・水・崖など'}）。つなぎたい相手の手前の空いた升を指す")
    path = search(grid, s, [g], from_dir, to_dir)
    return path, tasks(path, belt, raw["underground"])
