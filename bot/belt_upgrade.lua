local s = game.surfaces[1]
local q = helpers.json_to_table(ARGS)
local TYPES = {"transport-belt", "underground-belt", "splitter"}
local WAY = {[0] = "north", [4] = "east", [8] = "south", [12] = "west"}
local function fail(m) rcon.print(helpers.table_to_json{error = m}) end
if not prototypes.entity[q.tier .. "-transport-belt"] then return fail("その速さのベルトはない: " .. q.tier) end
local e = s.find_entities_filtered{type = TYPES, position = {q.x, q.y}, radius = 0.6, force = "player", limit = 1}[1]
if not e then return fail("そこにベルトがない") end
local out, seen, stop = {}, {}, "道の終わり"
while e do
  if seen[e.unit_number] then stop = "もう通った所に戻った" break end
  seen[e.unit_number] = true
  local item = q.tier .. "-" .. e.type
  if e.name ~= item then
    out[#out + 1] = {type = "place", item = item, position = {e.position.x, e.position.y}, direction = WAY[e.direction],
      underground = e.type == "underground-belt" and e.belt_to_ground_type or nil}
  end
  if q.tx and math.abs(e.position.x - q.tx) < 0.6 and math.abs(e.position.y - q.ty) < 0.6 then stop = "--to の所" break end
  local nexts = e.type == "underground-belt" and e.belt_to_ground_type == "input" and {e.underground_belt_neighbour} or e.belt_neighbours.outputs
  if #nexts > 1 and not q.tx then stop = string.format("分かれ道の分配器 (%g, %g)", e.position.x, e.position.y) break end
  local best = nexts[1]
  if #nexts > 1 then
    for _, n in pairs(nexts) do
      if (n.position.x - q.tx) ^ 2 + (n.position.y - q.ty) ^ 2 < (best.position.x - q.tx) ^ 2 + (best.position.y - q.ty) ^ 2 then best = n end
    end
  end
  e = best
end
if q.tx and stop ~= "--to の所" then return fail("--to の所に着かなかった（" .. stop .. "）") end
rcon.print(helpers.table_to_json{tasks = out, stop = stop})
