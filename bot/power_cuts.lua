local out, left = {}, {}
local function next_poles(p)
  local o = {}
  local w = p.get_wire_connector(defines.wire_connector_id.pole_copper, false)
  for _, con in pairs(w and w.connections or {}) do
    local t = con.target.owner
    if t.valid and t.type == "electric-pole" then o[#o + 1] = t end
  end
  return o
end
local function feeds_something(pole)
  local seen, todo = {[pole.unit_number] = true}, {pole}
  while #todo > 0 do
    local p = table.remove(todo)
    local d = p.prototype.get_supply_area_distance(p.quality)
    local box = {{p.position.x - d, p.position.y - d}, {p.position.x + d, p.position.y + d}}
    for _, e in pairs(p.surface.find_entities_filtered{area = box, force = p.force}) do
      if e.type ~= "electric-pole" and e.prototype.electric_energy_source_prototype then return true end
    end
    for _, o in pairs(next_poles(p)) do
      if not seen[o.unit_number] then seen[o.unit_number] = true todo[#todo + 1] = o end
    end
  end
  return false
end
for _, cut in pairs(storage.power_cuts or {}) do
  local sides, ids = {}, {}
  for _, p in pairs(cut.near) do
    if p.valid and not ids[p.electric_network_id] then
      ids[p.electric_network_id] = true
      if feeds_something(p) then sides[#sides + 1] = string.format("(%g, %g)", p.position.x, p.position.y) end
    end
  end
  if #sides > 1 then
    left[#left + 1] = cut
    out[#out + 1] = string.format("(%g, %g) を外した所: %s", cut.position.x, cut.position.y, table.concat(sides, " と "))
  end
end
storage.power_cuts = left
rcon.print(table.concat(out, "\n"))
