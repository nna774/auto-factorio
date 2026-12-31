local f = game.forces.player
local st = defines.entity_status
local MARKS = {
  [st.no_ammo] = "弾がない", [st.no_fuel] = "燃料がない", [st.no_power] = "電気が来ない", [st.low_power] = "電気が足りない",
  [st.not_plugged_in_electric_network] = "電柱につながっていない", [st.frozen] = "凍っている"
}
local function resting(b)
  if b.type ~= "boiler" then return false end
  for _, i in pairs(b.surface.find_entities_filtered{type = "inserter", position = b.position, radius = 4}) do
    if i.drop_target == b and i.status == st.disabled_by_control_behavior then return true end
  end
  return false
end
local o = {}
for name, planet in pairs(game.planets) do
  local s = planet.surface
  local pre = name == "nauvis" and "" or name .. " の "
  local marks = {}
  for _, e in pairs(s and s.find_entities_filtered{force = f} or {}) do
    local what = e.type ~= "entity-ghost" and MARKS[e.status]
    if what and not (e.status == st.no_fuel and resting(e)) then
      local m = marks[what .. e.name] or {n = 0, what = what, name = e.name, at = {}}
      marks[what .. e.name] = m
      m.n = m.n + 1
      if m.n <= 5 then m.at[m.n] = string.format("(%g, %g)", e.position.x, e.position.y) end
    end
  end
  for _, m in pairs(marks) do
    local kind = prototypes.entity[m.name].type
    local fed = m.what == MARKS[st.no_fuel] and (kind == "furnace" or kind == "boiler" or kind == "mining-drill")
    o[#o + 1] = string.format("%s%s: %s %d 台 %s%s%s", pre, m.what, m.name, m.n, table.concat(m.at, "、"), m.n > 5 and " など" or "", fed and "（手で足さない。燃料が届く道を直すか、電気の物に替えるか、外す）" or "")
  end
  local dry = {}
  for _, e in pairs(s and s.find_entities_filtered{type = "mining-drill", force = f} or {}) do
    if e.status == st.no_minable_resources and not e.to_be_deconstructed() then dry[#dry + 1] = string.format("(%g, %g)", e.position.x, e.position.y) end
  end
  if #dry > 0 then o[#o + 1] = string.format("%s掘る所のない掘削機 %d 台（例 %s。全部の場所は map）。mine で外して、新しい鉱山で使う", pre, #dry, table.concat(dry, "、", 1, math.min(3, #dry))) end
  for _, i in pairs(s and s.find_entities_filtered{type = "inserter", force = f} or {}) do
    local m = i.drop_target
    local r = i.status == st.waiting_for_space_in_destination and m and m.type == "assembling-machine" and i.held_stack.valid_for_read and m.get_recipe()
    if r then
      local held, uses = i.held_stack.name, false
      for _, x in pairs(r.ingredients) do uses = uses or x.name == held end
      if not uses then o[#o + 1] = string.format("%s腕 (%g, %g) が %s をつかんだまま止まっている。%s を作る %s (%g, %g) は使わない品。腕を外して置き直し、箱の注文からその品を消す", pre, i.position.x, i.position.y, held, r.name, m.name, m.position.x, m.position.y) end
    end
  end
end
rcon.print(table.concat(o, "\n"))
