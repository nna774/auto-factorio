local q = helpers.json_to_table(ARGS)
local s = game.surfaces[1]
local f = game.forces.player
local X, Y, N = q.x, q.y, q.n
local reach, lane = 8.5, 8
local enemies = {}
for _, e in pairs(s.find_entities_filtered{force = "enemy", type = {"unit-spawner", "turret"}, position = {X, Y}, radius = 70}) do
  if f.is_chunk_charted(s, {math.floor(e.position.x / 32), math.floor(e.position.y / 32)}) then enemies[#enemies + 1] = e end
end
if #enemies == 0 then rcon.print(helpers.table_to_json{error = "そこから 70 マス以内に、地図に出ている巣もワームもない"}) return end
local function dist(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
table.sort(enemies, function(a, b) return dist(a.position.x, a.position.y, X, Y) < dist(b.position.x, b.position.y, X, Y) end)
local start
for _, p in pairs(s.find_entities_filtered{type = "electric-pole", force = f, position = {X, Y}, radius = 150}) do
  local fed = false
  if p.electric_network_id then for _ in pairs(p.electric_network_statistics.output_counts) do fed = true break end end
  if fed then
    local d = dist(p.position.x, p.position.y, X, Y)
    if not start or d < start.d then start = {x = p.position.x, y = p.position.y, d = d} end
  end
end
if not start then rcon.print(helpers.table_to_json{error = "150 マス以内に、電気の来ている電柱がない"}) return end
local tx, ty, seen = 0, 0, 0
for i = 1, math.min(8, #enemies) do tx, ty, seen = tx + enemies[i].position.x, ty + enemies[i].position.y, seen + 1 end
tx, ty = tx / seen, ty / seen
local l = math.max(0.1, dist(X, Y, tx, ty))
local ux, uy = (tx - X) / l, (ty - Y) / l
local vx, vy = -uy, ux
local used, tasks = {}, {}
local function free(name, x, y, half)
  if not s.can_place_entity{name = name, position = {x, y}, force = f, build_check_type = defines.build_check_type.manual} then return false end
  for _, u in pairs(used) do if math.abs(u.x - x) < u.h + half - 0.01 and math.abs(u.y - y) < u.h + half - 0.01 then return false end end
  return true
end
local function add(t) tasks[#tasks + 1] = t end
local function walk(x, y) add{type = "walk", position = {math.floor(x * 2) / 2, math.floor(y * 2) / 2}, unsafe = true} end
local function pole(x, y, from)
  local best
  for dx = -3, 3 do for dy = -3, 3 do
    local px, py = math.floor(x) + 0.5 + dx, math.floor(y) + 0.5 + dy
    local d = dist(px, py, x, y)
    if (not from or dist(px, py, from.x, from.y) <= 9) and (not best or d < best.d) and free("medium-electric-pole", px, py, 0.5) then best = {x = px, y = py, d = d} end
  end end
  if best then
    used[#used + 1] = {x = best.x, y = best.y, h = 0.5}
    add{type = "place", item = "medium-electric-pole", position = {best.x, best.y}, optional = true, unsafe = true}
  end
  return best
end
local poles, gaps = 0, {}
local a = {x = start.x, y = start.y}
while dist(a.x, a.y, X, Y) > 9 do
  local left = dist(a.x, a.y, X, Y)
  local wx, wy = (X - a.x) / left, (Y - a.y) / left
  local nx, ny = a.x + wx * reach, a.y + wy * reach
  walk(a.x + wx * 3 + vx * 3, a.y + wy * 3 + vy * 3)
  local p = pole(nx, ny, a)
  if not p or dist(p.x, p.y, X, Y) >= left - 0.5 then gaps[#gaps + 1] = string.format("(%.1f, %.1f)", nx, ny) break end
  poles, a = poles + 1, p
  if pole(p.x + vx * lane, p.y + vy * lane, p) then poles = poles + 1 end
end
local count, lasers, prev = 0, {}, {}
local cols = math.ceil(N / 7)
local order = {}
for i = 0, cols - 1 do order[#order + 1] = (i % 2 == 0 and -1 or 1) * math.ceil(i / 2) end
for _, i in ipairs(order) do
  if count < N then
    local cx, cy = X + vx * lane * i, Y + vy * lane * i
    walk(cx - ux * 3, cy - uy * 3)
    local near = a
    for _, p in pairs(prev) do if dist(p.x, p.y, cx, cy) < dist(near.x, near.y, cx, cy) then near = p end end
    local p = pole(cx, cy, near)
    if p then
      poles = poles + 1
      prev[#prev + 1] = p
      local spots = {}
      for dx = -4, 3 do for dy = -4, 3 do
        local x, y = p.x + dx + 0.5, p.y + dy + 0.5
        spots[#spots + 1] = {x = x, y = y, score = (x - p.x) * ux + (y - p.y) * uy}
      end end
      table.sort(spots, function(m, n) if m.score ~= n.score then return m.score > n.score end return m.x < n.x end)
      local here = 0
      for _, c in ipairs(spots) do
        if here < 8 and count < N and free("laser-turret", c.x, c.y, 1) then
          used[#used + 1] = {x = c.x, y = c.y, h = 1}
          lasers[#lasers + 1] = c
          here, count = here + 1, count + 1
          add{type = "place", item = "laser-turret", position = {c.x, c.y}, optional = true, unsafe = true}
        end
      end
    else
      gaps[#gaps + 1] = string.format("(%.1f, %.1f)", cx, cy)
    end
  end
end
walk(X - ux * 8, Y - uy * 8)
walk(X - ux * 40, Y - uy * 40)
local hit, out, hurt = {n = 0, w = 0}, {n = 0, w = 0}, 0
local RANGE = {["small-worm-turret"] = 25, ["medium-worm-turret"] = 30, ["big-worm-turret"] = 38, ["behemoth-worm-turret"] = 48}
for _, e in pairs(enemies) do
  local d = 1e9
  for _, c in pairs(lasers) do d = math.min(d, dist(c.x, c.y, e.position.x, e.position.y)) end
  local k = e.type == "unit-spawner" and "n" or "w"
  if d <= 24 then hit[k] = hit[k] + 1 else
    out[k] = out[k] + 1
    if k == "w" and d <= (RANGE[e.name] or 38) then hurt = hurt + 1 end
  end
end
local bugs = 0
local bx, by = X - start.x, Y - start.y
local bl = math.max(0.1, bx * bx + by * by)
for _, e in pairs(s.find_entities_filtered{force = "enemy", type = "unit", position = {(X + start.x) / 2, (Y + start.y) / 2}, radius = math.sqrt(bl) / 2 + 40}) do
  local t = math.max(0, math.min(1, ((e.position.x - start.x) * bx + (e.position.y - start.y) * by) / bl))
  if dist(e.position.x, e.position.y, start.x + bx * t, start.y + by * t) <= 40 and f.is_chunk_visible(s, {math.floor(e.position.x / 32), math.floor(e.position.y / 32)}) then bugs = bugs + 1 end
end
rcon.print(helpers.table_to_json{bugs = bugs, tasks = tasks, poles = poles, lasers = count, gaps = gaps, hit = hit, out = out, hurt = hurt, start = start})
