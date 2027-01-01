local f = game.forces.player
local here = remote.call("claude", "character")
local o, none = {}, {}
for _, s in pairs(game.surfaces) do
  if s.planet then
    for _, net in pairs(f.logistic_networks[s.name] or {}) do
      local cell = net.cells[1]
      if cell and cell.owner.type == "roboport" then
        local p = cell.owner.position
        local kits = net.get_item_count("repair-pack")
        local line = string.format("%s (%.0f, %.0f) ポート %d: 建設ロボット %d 台（空き %d）、物流 %d 台、キット %d", s.name, p.x, p.y, #net.cells, net.all_construction_robots, net.available_construction_robots, net.all_logistic_robots, kits)
        o[#o + 1] = line
        if net.all_construction_robots == 0 then none[#none + 1] = string.format("%s (%.0f, %.0f)", s.name, p.x, p.y) end
      end
    end
  end
end
if not ONLY_EMPTY then table.sort(o) for _, l in ipairs(o) do rcon.print(l) end end
if #none > 0 then rcon.print("【建設ロボットが 0 台のロボットポート】" .. table.concat(none, "、") .. "。材料があっても、壊れた物が直らない。ロボットを 7 台以上入れる") end
