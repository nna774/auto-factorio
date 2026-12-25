local s = game.surfaces[1]
local f = game.forces.player
local groups, outside, n = {}, {}, 0
local kinds = {}
local marks, places = {}, {}
for _, g in pairs(s.find_entities_filtered{name = "entity-ghost", force = f}) do marks[#marks + 1] = {g, g.ghost_prototype} end
for _, e in pairs(s.find_entities_filtered{to_be_upgraded = true, force = f}) do marks[#marks + 1] = {e, (e.get_upgrade_target())} end
for _, m in pairs(marks) do
  local g, proto = m[1], m[2]
  n = n + 1
  local cell = math.floor(g.position.x / 64) .. "/" .. math.floor(g.position.y / 64)
  local pl = places[cell] or {n = 0, x = 0, y = 0}
  pl.n, pl.x, pl.y = pl.n + 1, pl.x + g.position.x, pl.y + g.position.y
  places[cell] = pl
  local nets = s.find_logistic_networks_by_construction_area(g.position, f)
  local it = proto.items_to_place_this[1]
  if #nets == 0 then
    kinds[proto.name] = (kinds[proto.name] or 0) + 1
    outside[#outside + 1] = string.format("%s (%g, %g)", proto.name, g.position.x, g.position.y)
  else
    local id = nets[1].network_id
    groups[id] = groups[id] or {nets = nets, need = {}, at = {}}
    groups[id].need[it.name] = (groups[id].need[it.name] or 0) + it.count
    groups[id].at[it.name] = groups[id].at[it.name] or string.format("(%g, %g)", g.position.x, g.position.y)
  end
end
rcon.print("まだ建っていない印 " .. n .. " 個（置き換えも含む）")
local spots = {}
for _, pl in pairs(places) do spots[#spots + 1] = pl end
if #spots > 1 then
  table.sort(spots, function(a, b) return a.n > b.n end)
  local o = {}
  for i = 1, math.min(8, #spots) do o[i] = string.format("(%.0f, %.0f) のあたり %d", spots[i].x / spots[i].n, spots[i].y / spots[i].n, spots[i].n) end
  rcon.print("場所ごと: " .. table.concat(o, "、"))
end
if #outside > 0 then
  local o = {}
  for name, k in pairs(kinds) do o[#o + 1] = name .. " " .. k end
  rcon.print("範囲の外の印: " .. table.concat(o, "、"))
end
if #outside > 0 then rcon.print("ロボットポートの範囲の外 " .. #outside .. " 個: " .. table.concat(outside, "、", 1, math.min(5, #outside)) .. "（手で置くか、ロボットポートを足す）") end
local down, far = 0, 0
for _, e in pairs(s.find_entities_filtered{to_be_deconstructed = true}) do
  down = down + 1
  if #s.find_logistic_networks_by_construction_area(e.position, f) == 0 then far = far + 1 end
end
if down > 0 then rcon.print("まだ片付いていない撤去の印 " .. down .. " 個" .. (far > 0 and "（うち " .. far .. " 個はロボットポートの範囲の外）" or "")) end
for _, g in pairs(groups) do
  local o = {}
  for name, want in pairs(g.need) do
    local have = 0
    for _, net in pairs(g.nets) do have = have + net.get_item_count(name) end
    o[#o + 1] = name .. " " .. want .. (have < want and "（倉庫に " .. have .. "。足りない）" or "") .. " 例 " .. g.at[name]
  end
  rcon.print("要る物: " .. table.concat(o, "、"))
end
for _, r in pairs(s.find_entities_filtered{type = "roboport", force = f}) do
  local net = r.logistic_network
  local low = r.energy < r.electric_buffer_size * 0.2
  rcon.print(string.format("ロボットポート (%g, %g): 建設の範囲 ±%d、空いている建設ロボット %d / %d%s", r.position.x, r.position.y,
    r.logistic_cell and r.logistic_cell.construction_radius or 0, net and net.available_construction_robots or 0, net and net.all_construction_robots or 0,
    low and "、電気が足りない（" .. math.floor(r.energy / r.electric_buffer_size * 100) .. "%）" or ""))
end
