local f = game.forces.player
local remembered = {}
for _, l in pairs(storage.lost or {}) do remembered[l.surface .. l.name .. l.position.x .. "," .. l.position.y] = l end
local groups, old, idle = {}, 0, 0
for _, s in pairs(game.surfaces) do
  for _, e in pairs(s.find_entities_filtered{type = "corpse"}) do
    local name = e.name:match("^(.*)%-remnants$")
    local proto = name and prototypes.entity[name]
    if proto and f.is_chunk_charted(s, {math.floor(e.position.x / 32), math.floor(e.position.y / 32)}) then
      local p = e.position
      local area = {{p.x - 0.4, p.y - 0.4}, {p.x + 0.4, p.y + 0.4}}
      local standing = false
      for _, b in pairs(s.find_entities_filtered{area = area, force = f}) do
        if b.type ~= "character" and not b.type:find("robot") then standing = true break end
      end
      local l = remembered[s.name .. name .. p.x .. "," .. p.y]
      if not standing and not l then
        old = old + 1
      elseif not standing and proto.type:find("turret") and s.count_entities_filtered{force = f, position = p, radius = 60, limit = 1, type = {"mining-drill", "furnace", "assembling-machine", "lab", "boiler", "generator", "reactor", "rocket-silo", "container", "roboport", "train-stop", "accumulator"}} == 0 then
        idle = idle + 1
      elseif not standing then
        local key = s.name .. math.floor(p.x / 48) .. "," .. math.floor(p.y / 48)
        local g = groups[key] or {n = 0, s = s, list = {}}
        groups[key] = g
        g.n = g.n + 1
        g.list[g.n] = string.format("%s (%g, %g)%s", name, p.x, p.y, proto.supports_direction and l.direction and l.direction ~= "north" and " " .. l.direction or "")
      end
    end
  end
end
local sorted, o = {}, {}
for _, g in pairs(groups) do table.sort(g.list) sorted[#sorted + 1] = g end
table.sort(sorted, function(a, b) return a.n > b.n end)
for i, g in ipairs(sorted) do
  if i > 12 then o[#o + 1] = "ほか " .. #sorted - 12 .. " か所" break end
  o[#o + 1] = (g.s.name == "nauvis" and "" or g.s.name .. " の ") .. g.n .. " 個: " .. table.concat(g.list, "、", 1, math.min(12, g.n)) .. (g.n > 12 and " など" or "")
end
if #o > 0 then
  rcon.print("壊されて、建てる印も残っていない所（残骸だけ。ロボットは直さない。要る物は place で置き直す）:\n  " .. table.concat(o, "\n  "))
  if old + idle > 0 then rcon.print(string.format("  （このほか、ずっと前の残骸 %d 個、まわりに守る物のないタレット %d 個。置き直さなくてよい）", old, idle)) end
end
