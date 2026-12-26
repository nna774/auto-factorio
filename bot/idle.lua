local f = game.forces.player
local st = defines.entity_status
local o = {}
for name, planet in pairs(game.planets) do
  local s = planet.surface
  local pre = name == "nauvis" and "" or name .. " の "
  local dry = {}
  for _, e in pairs(s and s.find_entities_filtered{type = "mining-drill", force = f} or {}) do
    if e.status == st.no_minable_resources and not e.to_be_deconstructed() then dry[#dry + 1] = string.format("(%g, %g)", e.position.x, e.position.y) end
  end
  if #dry > 0 then o[#o + 1] = string.format("%s掘る所のない掘削機 %d 台（例 %s。全部の場所は map）。mine で外して、新しい鉱山で使う", pre, #dry, table.concat(dry, "、", 1, math.min(3, #dry))) end
  for _, i in pairs(s and s.find_entities_filtered{type = "inserter", force = f, status = st.waiting_for_space_in_destination} or {}) do
    local m = i.drop_target
    local r = m and m.type == "assembling-machine" and i.held_stack.valid_for_read and m.get_recipe()
    if r then
      local held, uses = i.held_stack.name, false
      for _, x in pairs(r.ingredients) do uses = uses or x.name == held end
      if not uses then o[#o + 1] = string.format("%s腕 (%g, %g) が %s をつかんだまま止まっている。%s を作る %s (%g, %g) は使わない品。腕を外して置き直し、箱の注文からその品を消す", pre, i.position.x, i.position.y, held, r.name, m.name, m.position.x, m.position.y) end
    end
  end
end
rcon.print(table.concat(o, "\n"))
