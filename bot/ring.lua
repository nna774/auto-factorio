local q = helpers.json_to_table(ARGS)
local s = game.surfaces[1]
local f = game.forces.player
local function say(t) rcon.print(helpers.table_to_json(t)) end
local function dist(a, x, y) return math.sqrt((a.x - x) ^ 2 + (a.y - y) ^ 2) end
local function fed(p)
  if p.electric_network_id then for _ in pairs(p.electric_network_statistics.output_counts) do return true end end
  return false
end
local at, from
for _, p in pairs(s.find_entities_filtered{type = "electric-pole", name = "medium-electric-pole", force = f, position = {q.x, q.y}, radius = 9}) do
  if fed(p) then
    local d = dist(p.position, q.x, q.y)
    if d <= 2 and (not at or d < at.d) then at = {x = p.position.x, y = p.position.y, d = d} end
    if not from or d < from.d then from = {x = p.position.x, y = p.position.y, d = d} end
  end
end
local tasks = {}
local pole = at
if not at then
  if not from then say{error = "9 マス以内に、電気の来ている中型電柱がない"} return end
  for dx = -2, 2 do for dy = -2, 2 do
    local x, y = math.floor(q.x) + 0.5 + dx, math.floor(q.y) + 0.5 + dy
    local d = dist({x = x, y = y}, q.x, q.y)
    if dist(from, x, y) <= 9 and (not pole or d < pole.d) and s.can_place_entity{name = "medium-electric-pole", position = {x, y}, force = f, build_check_type = defines.build_check_type.manual} then pole = {x = x, y = y, d = d} end
  end end
  if not pole then say{error = "その場所に、電柱を置けるすきまがない"} return end
end
local near
for _, e in pairs(s.find_entities_filtered{force = "enemy", type = {"unit-spawner", "turret", "unit"}, position = {pole.x, pole.y}, radius = 70}) do
  local c = {math.floor(e.position.x / 32), math.floor(e.position.y / 32)}
  local seen = e.type == "unit" and f.is_chunk_visible(s, c) or e.type ~= "unit" and f.is_chunk_charted(s, c)
  if seen and (not near or dist(e.position, pole.x, pole.y) < near.d) then near = {x = e.position.x, y = e.position.y, d = dist(e.position, pole.x, pole.y)} end
end
local ux, uy = 0, 1
if near and near.d > 0.1 then ux, uy = (pole.x - near.x) / near.d, (pole.y - near.y) / near.d end
local function half(v) return math.floor(v * 2) / 2 end
tasks[1] = {type = "walk", position = {half(pole.x + ux * 6), half(pole.y + uy * 6)}, radius = 1.5, unsafe = true}
if not at then tasks[2] = {type = "place", item = "medium-electric-pole", position = {pole.x, pole.y}} end
local spots = {{-2.5, -2.5}, {2.5, -2.5}, {-2.5, 2.5}, {2.5, 2.5}, {-0.5, -2.5}, {-0.5, 2.5}, {-2.5, -0.5}, {2.5, -0.5}}
for dx = -3.5, 3.5 do for dy = -3.5, 3.5 do spots[#spots + 1] = {dx, dy} end end
local used, n = {}, 0
for _, c in ipairs(spots) do
  local x, y = pole.x + c[1], pole.y + c[2]
  local ok = n < 8 and math.max(math.abs(c[1]), math.abs(c[2])) >= 1.5 and s.can_place_entity{name = "laser-turret", position = {x, y}, force = f, build_check_type = defines.build_check_type.manual}
  for _, u in pairs(used) do if math.abs(u[1] - x) < 2 and math.abs(u[2] - y) < 2 then ok = false end end
  if ok then
    n = n + 1
    used[n] = {x, y}
    tasks[#tasks + 1] = {type = "place", item = "laser-turret", position = {x, y}, optional = true}
  end
end
tasks[#tasks + 1] = {type = "wait", ticks = 300}
say{tasks = tasks, lasers = n, pole = pole, new = not at, near = near}
