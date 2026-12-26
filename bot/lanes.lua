local f = game.forces.player
local st = defines.entity_status
local o = {}
local function at(p) return string.format("(%g, %g)", p.x, p.y) end
for name, planet in pairs(game.planets) do
  local s = planet.surface
  local pre = name == "nauvis" and "" or name .. " の "
  local by = {}
  for _, e in pairs(s and s.find_entities_filtered{type = {"mining-drill", "inserter"}, force = f} or {}) do
    if e.status == st.waiting_for_space_in_destination then
      local b = e.drop_target
      if b and b.type == "transport-belt" then
        local l, r = b.get_transport_line(1), b.get_transport_line(2)
        local a, c = #l, #r
        if math.abs(a - c) >= 3 and math.min(a, c) <= 1 then
          local full = a > c and l or r
          local item = full[1].valid_for_read and full[1].name or "?"
          local k = item .. (a > c and "左" or "右") .. math.floor(b.position.x / 64) .. "," .. math.floor(b.position.y / 64)
          local g = by[k] or {n = 0, item = item, side = a > c and "左" or "右", p = b.position}
          by[k] = g
          g.n = g.n + 1
        end
      end
    end
  end
  for _, g in pairs(by) do
    if g.n >= 3 and not g.item:find("science%-pack") then o[#o + 1] = string.format("%s%s のベルト %s: %s の車線だけ満杯で、もう片方は空き。置けずに休んでいる機械 %d 台。先で足りていない品なら、2 本に分けて両側から合流させる", pre, g.item, at(g.p), g.side, g.n) end
  end
  for _, stop in pairs(s and s.find_entities_filtered{type = "train-stop", force = f} or {}) do
    local boxes, seen = {}, {}
    local t = stop.get_stopped_train()
    for w, wagon in pairs(t and t.cargo_wagons or {}) do
      for _, i in pairs(s.find_entities_filtered{type = "inserter", position = wagon.position, radius = 5, force = f}) do
        local box = i.pickup_target == wagon and i.drop_target
        if box and (box.type == "container" or box.type == "logistic-container") and not seen[box.unit_number] then
          seen[box.unit_number] = true
          local v = box.get_inventory(defines.inventory.chest)
          local b = boxes[w] or {full = 0, n = 0, p = box.position}
          boxes[w] = b
          b.n = b.n + 1
          if v.count_empty_stacks() == 0 then b.full = b.full + 1 end
        end
      end
    end
    local full, free = {}, 0
    for w, b in pairs(boxes) do
      if b.full == b.n then full[#full + 1] = w .. " 両目 " .. at(b.p) elseif b.full < b.n then free = free + 1 end
    end
    if #full > 0 and free > 0 then o[#o + 1] = string.format("%s駅 %s: %s の箱だけ全部満杯で、列車が降ろしきれない。その箱の出口をふやす", pre, stop.backer_name, table.concat(full, "、")) end
  end
  for _, silo in pairs(s and s.find_entities_filtered{type = "rocket-silo", force = f} or {}) do
    local inv = silo.get_inventory(defines.inventory.rocket_silo_rocket)
    local net = s.find_logistic_network_by_position(silo.position, f)
    for _, i in pairs(inv and net and not inv.is_empty() and inv.get_contents() or {}) do
      if net.get_item_count(i.name) == 0 then o[#o + 1] = string.format("%s発射台 %s: %s を %d 個積んだまま、倉庫にもう無い。手で足すと飛ばせる", pre, at(silo.position), i.name, i.count) end
    end
  end
end
rcon.print(table.concat(o, "\n"))
