local want = {}
for _, n in pairs(helpers.json_to_table(NAMES)) do
  if prototypes.item[n] then want[#want + 1] = n else rcon.print(n .. ": そんな品はない") end
end
local f = game.forces.player
local s = game.surfaces[1]
local ask = {}
for _, c in pairs(s.find_entities_filtered{type = "logistic-container", force = f}) do
  local p = c.get_requester_point()
  for _, q in pairs(p and p.filters or {}) do
    ask[q.name] = ask[q.name] or {}
    table.insert(ask[q.name], string.format("(%g, %g) %d/%d", c.position.x, c.position.y, c.get_item_count(q.name), q.count or 0))
  end
end
for _, net in pairs(f.logistic_networks[s.name] or {}) do
  local own = net.cells[1].owner
  local o = {}
  for _, n in pairs(want) do o[#o + 1] = n .. " " .. net.get_item_count(n) end
  rcon.print(string.format("%s (%.0f, %.0f): 空いている物流 %d / %d、建設 %d / %d%s",
    own.type == "character" and "手持ちのロボット" or "ロボットポート " .. #net.cells .. " 台の網、例", own.position.x, own.position.y,
    net.available_logistic_robots, net.all_logistic_robots, net.available_construction_robots, net.all_construction_robots,
    #o > 0 and "。網の中: " .. table.concat(o, "、") or ""))
  local load, list = {}, {}
  for _, b in pairs(net.logistic_robots) do
    for _, c in pairs(b.get_inventory(defines.inventory.robot_cargo).get_contents()) do load[c.name] = (load[c.name] or 0) + 1 end
  end
  for k, v in pairs(load) do list[#list + 1] = {v, k} end
  table.sort(list, function(a, b) return a[1] > b[1] end)
  for i, v in ipairs(list) do list[i] = v[2] .. " " .. v[1] .. " 台" end
  if #list > 0 then rcon.print("  いま運んでいる物: " .. table.concat(list, "、", 1, math.min(6, #list))) end
end
for _, n in pairs(want) do
  local t, sum = {}, 0
  for _, c in pairs(s.find_entities_filtered{type = {"container", "logistic-container"}, force = f}) do
    local k = c.get_item_count(n)
    if k > 0 then
      t[#t + 1] = {k, string.format("%d (%g, %g) %s", k, c.position.x, c.position.y, c.name)}
      sum = sum + k
    end
  end
  table.sort(t, function(a, b) return a[1] > b[1] end)
  local o = {}
  for i = 1, math.min(8, #t) do o[i] = t[i][2] end
  rcon.print(string.format("%s: 箱 %d 個に計 %d%s%s", n, #t, sum, #t > 0 and "。多い順に " .. table.concat(o, "、") or "", #t > 8 and " ほか" or ""))
  if ask[n] then rcon.print(string.format("  頼んでいる箱 %d 個（今の数/頼んだ数）: %s", #ask[n], table.concat(ask[n], "、"))) end
end
