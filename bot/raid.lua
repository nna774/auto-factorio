local x, y, r = XYR
local s = game.surfaces[1]
local f = game.forces.player
local function line(t)
  local o = {}
  for k, v in pairs(t) do o[#o + 1] = k .. " " .. v end
  table.sort(o)
  return #o > 0 and table.concat(o, "・") or "なし"
end
local foe, n, sx, sy = {}, 0, 0, 0
for _, e in pairs(s.find_entities_filtered{force = "enemy", type = "unit", position = {x, y}, radius = r}) do
  if f.is_chunk_visible(s, {math.floor(e.position.x / 32), math.floor(e.position.y / 32)}) then
    foe[e.name] = (foe[e.name] or 0) + 1
    n, sx, sy = n + 1, sx + e.position.x, sy + e.position.y
  end
end
rcon.print(string.format("見えている虫 %d 匹: %s%s", n, line(foe), n > 0 and string.format("（真ん中は (%.0f, %.0f)）", sx / n, sy / n) or ""))
for _, c in pairs(s.find_entities_filtered{force = f, type = "character", position = {x, y}, radius = r}) do
  rcon.print(string.format("つむぎの体力 %.0f / %.0f、いる所 (%.1f, %.1f)", c.health, c.max_health, c.position.x, c.position.y))
end
local live, bad = {}, {}
for _, t in pairs(s.find_entities_filtered{force = f, type = {"ammo-turret", "electric-turret", "fluid-turret"}, position = {x, y}, radius = r}) do
  live[t.name] = (live[t.name] or 0) + 1
  local why = t.type == "electric-turret" and t.energy == 0 and "電気なし" or t.type == "ammo-turret" and t.get_inventory(defines.inventory.turret_ammo).is_empty() and "弾なし" or t.health < t.max_health / 2 and "傷が半分を超えた"
  if why then bad[why] = (bad[why] or 0) + 1 end
end
rcon.print("立っているタレット: " .. line(live) .. (next(bad) and "（" .. line(bad) .. "）" or ""))
local flames = {}
for _, t in pairs(s.find_entities_filtered{force = f, type = "fluid-turret", position = {x, y}, radius = r}) do
  local oil = t.get_fluid(1)
  flames[#flames + 1] = string.format("(%g, %g) 倒した数 %d・%s", t.position.x, t.position.y, t.kills, oil and string.format("%s %.0f", oil.name, oil.amount) or "油なし")
end
if #flames > 0 then rcon.print("火炎放射タレット: " .. table.concat(flames, "、")) end
local marks = {}
for _, g in pairs(s.find_entities_filtered{type = "entity-ghost", force = f, position = {x, y}, radius = r}) do marks[g.ghost_name] = (marks[g.ghost_name] or 0) + 1 end
rcon.print("まだ建っていない印: " .. line(marks))
local net = s.find_closest_logistic_network_by_position({x, y}, f)
if net then
  local job, names = {}, {}
  for k, v in pairs(defines.robot_order_type) do names[v] = ({repair = "修理", construct = "建設", deconstruct = "撤去", upgrade = "置き換え"})[k] end
  for _, b in pairs(net.robots) do
    if b.valid and b.type == "construction-robot" then
      local q = b.robot_order_queue
      local k
      for _, o in pairs(q) do k = k or names[o.type] end
      if k then job[k] = (job[k] or 0) + 1 end
    end
  end
  rcon.print(string.format("建設ロボット: 全部で %d 台、空き %d 台。出ている仕事: %s", net.all_construction_robots, net.available_construction_robots, line(job)))
else
  rcon.print("ロボットの網がない")
end
