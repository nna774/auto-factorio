local st = defines.entity_status
local told = storage.told_refinery or {}
storage.told_refinery = told
local o = {}
for name, planet in pairs(game.planets) do
  local s = planet.surface
  for _, e in pairs(s and s.find_entities_filtered{name = "oil-refinery", force = "player"} or {}) do
    if e.status == st.full_output and (ALWAYS or name == "nauvis" and game.tick - (told[e.unit_number] or -36000) >= 36000) then
      told[e.unit_number] = game.tick
      local made, full = {}, {}
      local r = e.get_recipe()
      for _, p in pairs(r and r.products or {}) do made[p.name] = p.amount or 0 end
      for i = 1, e.fluids_count do
        local q = e.get_fluid(i)
        if q and made[q.name] and q.amount + made[q.name] > e.get_fluid_capacity(i) then full[#full + 1] = q.name end
      end
      o[#o + 1] = string.format("%s精製所 (%g, %g) が止まっている。行き場がない: %s", name == "nauvis" and "" or name .. " の ", e.position.x, e.position.y, #full > 0 and table.concat(full, "・") or "出口のどれか")
    end
  end
end
rcon.print(table.concat(o, "\n"))
