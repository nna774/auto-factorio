local o = {}
for name, planet in pairs(game.planets) do
  local s = planet.surface
  if s then
    for _, e in pairs(s.find_entities_filtered{force = "player", type = {"inserter", "assembling-machine", "mining-drill", "furnace", "lab", "beacon", "pump", "roboport", "electric-turret", "radar", "generator", "solar-panel", "accumulator"}}) do
      if e.prototype.electric_energy_source_prototype and not e.is_connected_to_electric_network()
        and s.count_entities_filtered{type = "entity-ghost", ghost_type = "electric-pole", position = e.position, radius = 10, limit = 1} == 0 then
        o[#o + 1] = string.format("%s%s (%g, %g)", name == "nauvis" and "" or name .. " の ", e.name, e.position.x, e.position.y)
      end
    end
  end
end
local now = table.concat(o, "、", 1, math.min(8, #o)) .. (#o > 8 and " ほか " .. #o - 8 .. " 台" or "")
if now ~= "" and now ~= storage.told_no_power then rcon.print(now) end
storage.told_no_power = now
