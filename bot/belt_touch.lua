local s = game.surfaces[1]
local a = helpers.json_to_table(ARGS)
local V = {north = {0, -1}, east = {1, 0}, south = {0, 1}, west = {-1, 0}}
local N = {[0] = "north", [4] = "east", [8] = "south", [12] = "west"}
local BELTS = {"transport-belt", "underground-belt", "splitter"}
local function key(x, y) return math.floor(x) .. "," .. math.floor(y) end
local gone, fed = {}, {}
for _, p in pairs(a.gone) do gone[key(p[1], p[2])] = true end
for _, t in pairs(a.belts) do
  local v = V[t.direction]
  if t.underground ~= "input" then fed[key(t.position[1] + v[1], t.position[2] + v[2])] = true end
end
local function belts_at(x, y)
  local o = s.find_entities_filtered{type = BELTS, position = {x, y}}
  for _, g in pairs(s.find_entities_filtered{type = "entity-ghost", ghost_type = BELTS, position = {x, y}}) do o[#o + 1] = g end
  return o
end
local cut, flow = {}, {}
local planned = {}
for _, t in pairs(a.belts) do planned[key(t.position[1], t.position[2])] = true end
for _, t in pairs(a.belts) do
  local x, y, pv = t.position[1], t.position[2], V[t.direction]
  local here = belts_at(x, y)[1]
  if here and not gone[key(x, y)] then
    local kind = here.type == "entity-ghost" and here.ghost_type or here.type
    if kind == "underground-belt" and not t.underground then cut[#cut + 1] = string.format("(%g, %g)", x, y) end
  elseif fed[key(x, y)] then
    for _, v in pairs(V) do
      local nx, ny = x - v[1], y - v[2]
      if not planned[key(nx, ny)] and not gone[key(nx, ny)] and not (pv[1] == -v[1] and pv[2] == -v[2]) then
        for _, b in pairs(belts_at(nx, ny)) do
          local kind = b.type == "entity-ghost" and b.ghost_type or b.type
          local d = V[N[b.direction]]
          if d and d[1] == v[1] and d[2] == v[2] and not (kind == "underground-belt" and b.belt_to_ground_type == "input") then
            flow[#flow + 1] = string.format("(%g, %g) → (%g, %g)", nx, ny, x, y)
          end
        end
      end
    end
  end
end
rcon.print(helpers.table_to_json{cut = table.concat(cut, "、"), flow = table.concat(flow, "、", 1, math.min(6, #flow))})
