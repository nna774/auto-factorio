local seen = {}
for _, r in pairs(game.surfaces[1].find_entities_filtered{type = "roboport", force = "player"}) do
  local net = r.logistic_network
  if net and not seen[net.network_id] then
    seen[net.network_id] = true
    local free = 0
    for _, c in pairs(net.storages) do free = free + c.get_inventory(defines.inventory.chest).count_empty_stacks() end
    if free == 0 then
      local stuck, held, at = 0, {}, nil
      for _, b in pairs(net.robots) do
        local got = b.get_inventory(defines.inventory.robot_cargo).get_contents()
        if #got > 0 then
          stuck = stuck + 1
          at = at or b.position
          for _, c in pairs(got) do held[c.name] = (held[c.name] or 0) + c.count end
        end
      end
      if stuck > 0 then
        local o = {}
        for k, v in pairs(held) do o[#o + 1] = k .. " " .. v end
        rcon.print(string.format("ロボットの荷物の置き場がない: %d 台が荷物（%s）を抱えたまま (%.0f, %.0f) の辺りで動けない。貯蔵チェスト（storage-chest）は %s。その辺りのロボットポートの物流の範囲に 1 つ置く",
          stuck, table.concat(o, "、"), at.x, at.y, #net.storages == 0 and "1 つもない" or (#net.storages .. " 個とも一杯")))
      end
    end
  end
end
