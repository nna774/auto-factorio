local s, f = game.surfaces[1], game.forces.player
local AGAIN = 36000
local seen = storage.loco_fed or {}
storage.loco_fed = seen
local o = {}
for _, t in pairs(game.train_manager.get_trains{surface = s, force = f}) do
  local rec = t.schedule and t.schedule.records or {}
  local at = t.state == defines.train_state.wait_station and t.station and t.station.valid and t.station.backer_name
  if at and #rec >= 2 then
    for _, dir in pairs(t.locomotives) do
      for _, e in pairs(dir) do
        local m = seen[e.unit_number] or {at = {}}
        seen[e.unit_number] = m
        m.at[at] = true
        for _, i in pairs(s.find_entities_filtered{type = "inserter", position = e.position, radius = 6, force = f}) do
          if i.drop_target == e then m.fed = true end
        end
        local all = true
        for _, r in pairs(rec) do if r.station and not m.at[r.station] then all = false end end
        if all and not m.fed and (ALWAYS or game.tick - (m.told or -AGAIN) >= AGAIN) then
          if not ALWAYS then m.told = game.tick end
          local n = 0
          for _, it in pairs(e.get_fuel_inventory().get_contents()) do n = n + it.count end
          o[#o + 1] = string.format("列車 %d の機関車（%s では (%g, %g)、燃料 残り %d 個）", t.id, at, e.position.x, e.position.y, n)
        end
      end
    end
  end
end
rcon.print(table.concat(o, "、"))
