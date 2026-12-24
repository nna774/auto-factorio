local out = {}
for _, t in pairs(game.train_manager.get_trains{surface = game.surfaces[1], force = "player"}) do
  local low = {}
  for _, dir in pairs(t.locomotives) do
    for _, e in pairs(dir) do
      local n = 0
      for _, it in pairs(e.get_fuel_inventory().get_contents()) do n = n + it.count end
      if n < 10 then low[#low + 1] = {at = {e.position.x, e.position.y}, fuel = n} end
    end
  end
  if #low > 0 and not t.manual_mode then
    local names = {}
    for _, r in pairs(t.schedule and t.schedule.records or {}) do names[#names + 1] = r.station end
    out[#out + 1] = {id = t.id, low = low, stations = table.concat(names, "・"), stuck = t.speed == 0 and t.state == defines.train_state.on_the_path}
  end
end
rcon.print(helpers.table_to_json(out))
