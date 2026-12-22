local s = game.surfaces[1]
local out = {}
local BELT = {["transport-belt"] = true, ["underground-belt"] = true, splitter = true}
for _, t in ipairs(helpers.json_to_table(ARGS)) do
  local e = s.find_entities_filtered{name = t.name, position = t.position, radius = 0.6, force = "player", limit = 1}[1]
  if e and e.type ~= "electric-pole" and e.prototype.electric_energy_source_prototype and not e.is_connected_to_electric_network() then
    out[#out + 1] = string.format("電気が来ていない: %s (%g, %g)。電柱の給電の範囲の外", e.name, e.position.x, e.position.y)
  end
  if e and e.type == "inserter" and e.pickup_target and BELT[e.pickup_target.type] and e.drop_target
     and (e.drop_target.type == "container" or e.drop_target.type == "logistic-container") and not e.get_filter(1) then
    local kinds, seen, n = {}, {}, 0
    local todo = {e.pickup_target}
    for i = 1, 12 do
      local b = todo[i]
      if not b then break end
      for k = 1, b.get_max_transport_line_index() do
        for _, st in pairs(b.get_transport_line(k).get_contents()) do if not seen[st.name] then seen[st.name] = true n = n + 1 kinds[n] = st.name end end
      end
      for _, up in pairs(b.belt_neighbours.inputs) do if up.type ~= "entity-ghost" then todo[#todo + 1] = up end end
    end
    if n > 1 then out[#out + 1] = string.format("フィルターなし: インサーター (%g, %g) は %s の流れるベルトから箱へ取る。要る物だけなら filter を付ける", e.position.x, e.position.y, table.concat(kinds, "・")) end
  end
end
rcon.print(table.concat(out, "\n"))
