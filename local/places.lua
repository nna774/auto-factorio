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
for k, g in pairs(stock) do if g.best >= 1 then box[#box + 1] = {k, g} end end
table.sort(box, function(a, b) return a[2].total > b[2].total end)
for i, v in ipairs(box) do box[i] = v[1] .. " " .. v[2].at end
rcon.print("作っている機械: " .. list(made))
rcon.print("掘っている所: " .. list(ore))
rcon.print("箱の中身（一番多い箱）: " .. table.concat(box, "、", 1, math.min(40, #box)))

local hot, plate = {}, {}
for _, e in pairs(s.find_entities_filtered{force = "player", type = {"furnace", "mining-drill", "boiler"}}) do
  local v = e.burner and e.get_fuel_inventory()
  if v and v.get_item_count() < 4 then hot[e.name] = (hot[e.name] or 0) + 1 end
  if e.type == "furnace" then for _, i in pairs(e.get_output_inventory().get_contents()) do plate[i.name] = (plate[i.name] or 0) + i.count end end
end
local function pairs_text(t) local o = {} for k, n in pairs(t) do o[#o + 1] = k .. " " .. n end return #o > 0 and table.concat(o, "、") or "なし" end
rcon.print("かまどにたまった板（gather で集める）: " .. pairs_text(plate))
rcon.print("燃料の少ない設備（refuel で入れる）: " .. pairs_text(hot))
local f, can = game.forces.player, {}
for _, n in pairs{"offshore-pump", "boiler", "steam-engine", "inserter", "lab", "automation-science-pack", "assembling-machine-1", "electric-mining-drill"} do can[#can + 1] = n .. (f.recipes[n].enabled and " ○" or " まだ") end
rcon.print("作れるか: " .. table.concat(can, "、"))
local labs = s.find_entities_filtered{force = "player", type = "lab"}
local packs = 0
for _, l in pairs(labs) do packs = packs + l.get_item_count("automation-science-pack") end
local q = f.current_research
rcon.print("発電所: " .. (f.get_entity_count("steam-engine") > 0 and "建っている" or "まだない") .. "。研究所: " .. (#labs > 0 and #labs .. " つ建っている（中の赤い研究パック " .. packs .. " 個）" or "まだない")
  .. "。研究: " .. (q and q.name .. " を進めている " .. math.floor(f.research_progress * 100) .. "%（必要な赤い研究パックは全部で " .. q.research_unit_count .. " 個）" or #labs > 0 and "何も積んでいない。research で積む" or "研究所ができてから"))
rcon.print("終わった研究: " .. (f.technologies["automation"].researched and "自動化（workshop が使える）" or "自動化はまだ") .. (f.technologies["logistics"].researched and "、物流" or ""))
