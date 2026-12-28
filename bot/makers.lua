local item = ITEM
local s = game.surfaces[1]
local st = {}
for k, v in pairs(defines.entity_status) do st[v] = k end
local o = {}
for _, e in pairs(s.find_entities_filtered{type = {"assembling-machine", "furnace"}, force = game.forces.player}) do
  local r = e.get_recipe()
  local hit = false
  for _, p in pairs(r and r.products or {}) do hit = hit or p.name == item end
  if hit then
    local lack = {}
    for _, i in pairs(r.ingredients) do
      local have = i.type == "fluid" and e.get_fluid_count(i.name) or e.get_item_count(i.name)
      if have < i.amount then lack[#lack + 1] = i.name end
    end
    o[#o + 1] = string.format("  (%g, %g) %s %s%s", e.position.x, e.position.y, e.name, st[e.status] or "-", #lack > 0 and "、足りない: " .. table.concat(lack, "・") or "")
  end
end
table.sort(o)
rcon.print(#o > 0 and item .. " を作る機械 " .. #o .. " 台\n" .. table.concat(o, "\n") or item .. " を作っている機械はない")
