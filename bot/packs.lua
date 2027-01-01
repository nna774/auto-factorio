local f = game.forces.player
local s = game.surfaces.nauvis
local labs = s.find_entities_filtered{type = "lab", force = f}
if #labs == 0 or not f.current_research then return end
local power = 0
for _, l in pairs(labs) do power = power + l.prototype.get_researching_speed() * (1 + f.laboratory_speed_modifier) end
local st = f.get_item_production_statistics(s)
local stock, order = {}, {}
local queue = SOON and {f.current_research} or f.research_queue
for _, t in ipairs(queue) do for _, i in pairs(t.research_unit_ingredients) do if not stock[i.name] then stock[i.name] = 0 order[#order + 1] = i.name end end end
for _, e in pairs(s.find_entities_filtered{type = {"lab", "transport-belt", "underground-belt", "splitter", "container", "logistic-container"}, force = f}) do
  for _, n in pairs(order) do stock[n] = stock[n] + e.get_item_count(n) end
end
local function halted(name)
  if st.get_flow_count{name = name, category = "input", precision_index = defines.flow_precision_index.one_minute} > 0 then return end
  local n, starved, why = 0, 0, {}
  for _, e in pairs(s.find_entities_filtered{type = "assembling-machine", force = f}) do
    local r = e.get_recipe()
    if r and r.name == name then
      n = n + 1
      if e.status == defines.entity_status.item_ingredient_shortage then starved = starved + 1 end
      for _, i in pairs(r.ingredients) do
        if i.type == "item" and e.get_item_count(i.name) < i.amount then why[i.name] = (why[i.name] or 0) + 1 end
      end
    end
  end
  local o = {}
  for k, v in pairs(why) do o[#o + 1] = k .. " が足りない " .. v .. " 台" end
  return starved * 2 > n and string.format("研究のパックを作るのが止まっている: %s は直近 1 分に 0 個（組立機 %d 台のうち、%s。在庫 %d）", name, n, table.concat(o, "、"), stock[name])
end
if SOON then
  for _, n in pairs(order) do
    local out = halted(n)
    if out then rcon.print(out) end
  end
end
local made = {}
for _, n in pairs(order) do
  made[n] = st.get_flow_count{name = n, category = "input", precision_index = defines.flow_precision_index.ten_minutes}
  for _, pf in pairs(f.platforms) do
    if pf.surface and pf.space_location and pf.space_location.name == "nauvis" then
      made[n] = made[n] + f.get_item_production_statistics(pf.surface).get_flow_count{name = n, category = "input", precision_index = defines.flow_precision_index.ten_minutes}
    end
  end
end
for _, t in ipairs(queue) do
  local o, first = {}, nil
  for _, i in pairs(t.research_unit_ingredients) do
    local need = 3600 * power / t.research_unit_energy * i.amount
    local left = need > made[i.name] and stock[i.name] / (need - made[i.name]) or nil
    if left and (not first or left < first[1]) then first = {left, i.name, need} end
    o[#o + 1] = string.format("%s %.0f/%.0f・在庫 %d", i.name:gsub("%-science%-pack", ""), made[i.name], need, stock[i.name])
  end
  if not SOON then
    rcon.print(string.format("  %s: %s → %s", t.name, table.concat(o, "、"), first and string.format("%s が先に切れる。約 %.0f 分もつ", first[2], first[1]) or "足りる"))
  elseif first and first[1] < 3 then
    rcon.print(string.format("研究のパックがもうすぐ切れる: %s は約 %.0f 分ぶん（在庫 %d、1 分に作る %.0f / 全部動かすのに要る %.0f）。作る線を直すか、足りるパックだけの研究を先頭にする", first[2], first[1], stock[first[2]], made[first[2]], first[3]))
  end
end
