local s = game.surfaces[1]
local SKIP = {wall = true, gate = true, ["electric-pole"] = true, ["transport-belt"] = true, ["underground-belt"] = true, splitter = true, pipe = true, ["pipe-to-ground"] = true, radar = true, ["ammo-turret"] = true, ["electric-turret"] = true, ["fluid-turret"] = true, ["land-mine"] = true, lamp = true, character = true, ["logistic-robot"] = true, ["construction-robot"] = true, ["entity-ghost"] = true, ["tile-ghost"] = true, ["cargo-pod"] = true, ["temporary-container"] = true, ["rail-signal"] = true, ["rail-chain-signal"] = true, ["train-stop"] = true, locomotive = true, ["cargo-wagon"] = true, ["fluid-wagon"] = true, ["offshore-pump"] = true, ["straight-rail"] = true, ["curved-rail-a"] = true, ["curved-rail-b"] = true, ["half-diagonal-rail"] = true}
local x0, y0, x1, y1 = -260, -200, 200, 200
local w, h = x1 - x0, y1 - y0
local box = {{x0, y0}, {x1, y1}}
local shut = {}
for _, e in pairs(s.find_entities_filtered{type = {"wall", "gate", "cliff"}, area = box}) do
  local x, y = math.floor(e.position.x - x0), math.floor(e.position.y - y0)
  for dy = -1, 1 do for dx = -1, 1 do shut[(y + dy) * w + x + dx] = true end end
end
for _, t in pairs(s.find_tiles_filtered{collision_mask = "water_tile", area = box}) do shut[(t.position.y - y0) * w + t.position.x - x0] = true end
local out, todo, n = {[0] = true}, {0}, 1
while n > 0 do
  local k = todo[n]
  n = n - 1
  local x = k % w
  local near = {x > 0 and k - 1 or -1, x < w - 1 and k + 1 or -1, k - w, k + w}
  for i = 1, 4 do
    local j = near[i]
    if j >= 0 and j < w * h and not out[j] and not shut[j] then
      out[j] = true
      n = n + 1
      todo[n] = j
    end
  end
end
local res = {}
for _, e in pairs(s.find_entities_filtered{force = "player", area = box}) do
  if not SKIP[e.type] and out[math.floor(e.position.y - y0) * w + math.floor(e.position.x - x0)] then res[#res + 1] = {e.name, e.position.x, e.position.y} end
end
rcon.print(helpers.table_to_json(res))
