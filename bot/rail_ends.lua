local s = game.surfaces[1]
local RAILS = {"straight-rail", "curved-rail-a", "curved-rail-b", "half-diagonal-rail"}
local out, seen = {}, {}
for _, t in ipairs(helpers.json_to_table(ARGS)) do
  local p = t.position
  for _, e in pairs(s.find_entities_filtered{type = RAILS, position = p, radius = 1.5, force = "player"}) do
    if not seen[e.unit_number] then
      seen[e.unit_number] = true
      for _, dir in pairs(defines.rail_direction) do
        local joined = false
        for _, turn in pairs{"straight", "left", "right"} do
          if e.get_connected_rail{rail_direction = dir, rail_connection_direction = defines.rail_connection_direction[turn]} then joined = true end
        end
        if not joined then
          local at = e.get_rail_end(dir).location.position
          for _, o in pairs(s.find_entities_filtered{type = RAILS, position = at, radius = 3.1, force = "player"}) do
            if o ~= e then
              local mine = false
              for _, d in pairs(defines.rail_direction) do
                for _, turn in pairs{"straight", "left", "right"} do
                  if e.get_connected_rail{rail_direction = d, rail_connection_direction = defines.rail_connection_direction[turn]} == o then mine = true end
                end
              end
              if not mine then
                out[#out + 1] = string.format("線路の端 (%g, %g) が、すぐそばの線路 (%g, %g) とつながっていない", at.x, at.y, o.position.x, o.position.y)
                break
              end
            end
          end
        end
      end
    end
  end
end
if #out > 0 then rcon.print(table.concat(out, "\n", 1, math.min(4, #out)) .. "\n端を合わせて敷き直す。走らせる前に `trains` で行き先への道があるかも見る") end
