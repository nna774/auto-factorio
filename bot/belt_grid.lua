local a = helpers.json_to_table(ARGS)
local s = game.surfaces[1]
local f = game.forces.player
local bp = prototypes.entity[a.belt]
if not bp or bp.type ~= "transport-belt" then rcon.print(helpers.table_to_json{error = tostring(a.belt) .. " はベルトの名前でない"}) return end
local ug = bp.related_underground_belt
local x0 = math.floor(math.min(a.from[1], a.to[1])) - a.margin
local x1 = math.floor(math.max(a.from[1], a.to[1])) + a.margin
local y0 = math.floor(math.min(a.from[2], a.to[2])) - a.margin
local y1 = math.floor(math.max(a.from[2], a.to[2])) + a.margin
if (x1 - x0) * (y1 - y0) > 160000 then rcon.print(helpers.table_to_json{error = "範囲が広すぎる。途中の点で分けて引く"}) return end
local area = {{x0, y0}, {x1 + 1, y1 + 1}}
local out = {box = {x0, y0, x1, y1}, reach = ug.max_underground_distance, underground = ug.name, enabled = f.recipes[ug.name] ~= nil and f.recipes[ug.name].enabled, blocked = {}, ore = {}, fed = {}, under = {}, sealed = {}}
local taken = {}
local skip = {resource = true, character = true, corpse = true, ["character-corpse"] = true, unit = true, ["item-entity"] = true, smoke = true, decorative = true, fish = true, projectile = true, locomotive = true, ["cargo-wagon"] = true, ["fluid-wagon"] = true}
local VEC = {[0] = {0, -1}, [4] = {1, 0}, [8] = {0, 1}, [12] = {-1, 0}}
for _, e in pairs(s.find_entities_filtered{area = area}) do
  if e.type == "entity-ghost" or not skip[e.type] and e.prototype.collision_mask.layers.object ~= nil or e.type == "transport-belt" or e.type == "underground-belt" or e.type == "splitter" or e.type:find("rail") then
    local b = e.bounding_box
    for x = math.floor(b.left_top.x + 0.05), math.ceil(b.right_bottom.x - 0.05) - 1 do
      for y = math.floor(b.left_top.y + 0.05), math.ceil(b.right_bottom.y - 0.05) - 1 do taken[x .. "," .. y] = {x, y} end
    end
  end
  if e.type == "transport-belt" or e.type == "splitter" or (e.type == "underground-belt" and e.belt_to_ground_type == "output") then
    local v = VEC[e.direction]
    local b = e.bounding_box
    for x = math.floor(b.left_top.x + 0.05), math.ceil(b.right_bottom.x - 0.05) - 1 do
      for y = math.floor(b.left_top.y + 0.05), math.ceil(b.right_bottom.y - 0.05) - 1 do out.fed[#out.fed + 1] = {x + v[1], y + v[2]} end
    end
  end
  if e.name == ug.name then out.under[#out.under + 1] = {math.floor(e.position.x), math.floor(e.position.y), (e.direction == 4 or e.direction == 12) and 1 or 0} end
  if e.type == "resource" then out.ore[#out.ore + 1] = {math.floor(e.position.x), math.floor(e.position.y)} end
end
for x = x0, x1 do for y = y0, y1 do
  local mask = s.get_tile(x, y).prototype.collision_mask.layers
  if mask.lava_tile or mask.empty_space then out.sealed[#out.sealed + 1] = {x, y} end
  if not taken[x .. "," .. y] and not s.can_place_entity{name = a.belt, position = {x + 0.5, y + 0.5}, force = f, build_check_type = defines.build_check_type.manual} then
    taken[x .. "," .. y] = {x, y}
  end
end end
local c = remote.call("claude", "character")
if c and c.surface == s then
  for dx = -1, 1 do for dy = -1, 1 do
    local x, y = math.floor(c.position.x) + dx, math.floor(c.position.y) + dy
    if taken[x .. "," .. y] and s.count_entities_filtered{area = {{x + 0.05, y + 0.05}, {x + 0.95, y + 0.95}}} == s.count_entities_filtered{area = {{x + 0.05, y + 0.05}, {x + 0.95, y + 0.95}}, type = "character"} and not s.get_tile(x, y).collides_with("player") then taken[x .. "," .. y] = nil end
  end end
end
for _, p in pairs(taken) do out.blocked[#out.blocked + 1] = p end
local at = s.find_entities_filtered{position = a.to, limit = 1, force = "player"}[1]
out.at_goal = at and at.name or nil
rcon.print(helpers.table_to_json(out))
