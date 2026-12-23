local s = game.surfaces[1]
local made, out = {}, {}
local function add(t, k, e)
  local g = t[k] or {n = 0, at = {}}
  g.n = g.n + 1
  if #g.at < 2 then g.at[#g.at + 1] = string.format("(%g, %g)", e.position.x, e.position.y) end
  t[k] = g
end
for _, e in pairs(s.find_entities_filtered{force = "player", type = {"assembling-machine", "furnace"}}) do
  local r = e.get_recipe() or (e.type == "furnace" and e.previous_recipe and e.previous_recipe.name)
  if r then add(made, type(r) == "string" and r or r.name or "?", e) end
end
local function list(t)
  local o = {}
  for k, g in pairs(t) do o[#o + 1] = {k, g} end
  table.sort(o, function(a, b) return a[1] < b[1] end)
  for i, v in ipairs(o) do o[i] = v[1] .. " x" .. v[2].n .. " " .. table.concat(v[2].at, " ") end
  return table.concat(o, "、")
end
local ore = {}
for _, e in pairs(s.find_entities_filtered{force = "player", type = "mining-drill"}) do
  if e.mining_target then add(ore, e.mining_target.name, e) end
end
local stock = {}
for _, e in pairs(s.find_entities_filtered{force = "player", type = {"container", "logistic-container"}}) do
  for _, c in pairs(e.get_inventory(defines.inventory.chest).get_contents()) do
    local g = stock[c.name] or {total = 0, best = 0}
    g.total = g.total + c.count
    if c.count > g.best then g.best, g.at = c.count, string.format("%d 個 (%g, %g)", c.count, e.position.x, e.position.y) end
    stock[c.name] = g
  end
end
local box = {}
for k, g in pairs(stock) do if g.best >= 20 then box[#box + 1] = {k, g} end end
table.sort(box, function(a, b) return a[2].total > b[2].total end)
for i, v in ipairs(box) do box[i] = v[1] .. " " .. v[2].at end
rcon.print("作っている機械: " .. list(made))
rcon.print("掘っている所: " .. list(ore))
rcon.print("箱の中身（一番多い箱）: " .. table.concat(box, "、", 1, math.min(40, #box)))
