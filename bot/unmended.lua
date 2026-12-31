local HARD = {["transport-belt"] = true, ["underground-belt"] = true, splitter = true, pipe = true, ["pipe-to-ground"] = true, ["electric-pole"] = true, ["straight-rail"] = true, ["curved-rail-a"] = true, ["curved-rail-b"] = true, ["half-diagonal-rail"] = true, pump = true, ["offshore-pump"] = true}
local AGAIN = 18000
local told = storage.told_unmended or {}
local keep, by, seen = {}, {}, {}
for _, l in pairs(storage.lost or {}) do
  local s = game.surfaces[l.surface]
  local at = l.surface .. "/" .. l.position.x .. "," .. l.position.y
  if s and not s.platform and not seen[at] then
    seen[at] = true
    local g = s.find_entities_filtered{name = "entity-ghost", position = l.position, radius = 0.5, force = "player", limit = 1}[1]
    if g and HARD[g.ghost_type] then
      local nets = s.find_logistic_networks_by_construction_area(g.position, "player")
      local have = 0
      for _, n in pairs(nets) do have = have + n.get_item_count(g.ghost_prototype.items_to_place_this[1].name) end
      local key = l.surface .. "/" .. g.ghost_name .. "/" .. (#nets > 0 and "net" or "far")
      local b = by[key] or {n = 0, have = 0, far = #nets == 0, name = g.ghost_name, p = l.position, tick = l.tick, s = l.surface}
      by[key] = b
      b.n = b.n + 1
      b.have = math.max(b.have, have)
      b.tick = math.min(b.tick, l.tick)
    end
  end
end
local o = {}
local c = remote.call("claude", "character")
local here = c and c.surface.name
for key, b in pairs(by) do
  if (b.far or b.have < b.n) and not (MENDABLE and b.far and b.s ~= here) then
    keep[key] = told[key]
    if ALWAYS or not told[key] or game.tick - told[key] >= AGAIN then
      if not ALWAYS then keep[key] = game.tick end
      o[#o + 1] = string.format("%s%s %d 個（例 (%g, %g)、%d 分前から）%s", b.s == "nauvis" and "" or b.s .. " の ", b.name, b.n, b.p.x, b.p.y, math.floor((game.tick - b.tick) / 3600), b.far and "ロボットの届かない所" or "倉庫に " .. b.have .. " 個")
    end
  end
end
storage.told_unmended = keep
table.sort(o)
rcon.print(table.concat(o, "、"))
