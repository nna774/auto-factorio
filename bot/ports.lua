local f = game.forces.player
local here = remote.call("claude", "character")
local o, none, dry = {}, {}, {}
local function hurt(s, net)
  local n, seen = 0, {}
  for _, cell in pairs(net.cells) do
    local q, r = cell.owner.position, cell.construction_radius
    for _, e in pairs(s.find_entities_filtered{force = f, area = {{q.x - r, q.y - r}, {q.x + r, q.y + r}}}) do
      if e.is_entity_with_health and e.unit_number and not seen[e.unit_number] and e.get_health_ratio() < 1 then seen[e.unit_number] = true n = n + 1 end
    end
  end
  return n
end
for _, s in pairs(game.surfaces) do
  if s.planet then
    for _, net in pairs(f.logistic_networks[s.name] or {}) do
      local cell = net.cells[1]
      if cell and cell.owner.type == "roboport" then
        local p = cell.owner.position
        local kits = net.get_item_count("repair-pack")
        local line = string.format("%s (%.0f, %.0f) ポート %d: 建設ロボット %d 台（空き %d）、物流 %d 台、キット %d", s.name, p.x, p.y, #net.cells, net.all_construction_robots, net.available_construction_robots, net.all_logistic_robots, kits)
        o[#o + 1] = line
        local n = kits == 0 and hurt(s, net) or 0
        if n > 0 then dry[#dry + 1] = string.format("%s (%.0f, %.0f) 傷んだ物 %d 個", s.name, p.x, p.y, n) end
        if net.all_construction_robots == 0 then none[#none + 1] = string.format("%s (%.0f, %.0f)", s.name, p.x, p.y) end
      end
    end
  end
end
if not ONLY_EMPTY then table.sort(o) for _, l in ipairs(o) do rcon.print(l) end end
if #none > 0 then rcon.print("【建設ロボットが 0 台のロボットポート】" .. table.concat(none, "、") .. "。材料があっても、壊れた物が直らない。ロボットを 7 台以上入れる") end
if #dry > 0 then rcon.print("【リペアキットが 0 個のロボットポート】" .. table.concat(dry, "、") .. "。ロボットがいても直らない。次の襲撃で壊される前に、ポートへ insert でキットを入れる（手持ちは基地の倉庫で request）") end
