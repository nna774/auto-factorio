local want = NAME
local s = game.surfaces[1]
local RAIL = {"straight-rail", "curved-rail-a", "curved-rail-b", "half-diagonal-rail"}
local function on_rail(p) return s.count_entities_filtered{type = RAIL, area = {{p.x - 0.4, p.y - 0.4}, {p.x + 0.4, p.y + 0.4}}, limit = 1} > 0 end
local stops, by = s.find_entities_filtered{type = "train-stop", force = "player"}, {}
for _, i in pairs(s.find_entities_filtered{type = "inserter", force = "player"}) do
  local loads, box
  local a, b = i.pickup_target, i.drop_target
  if a and a.type:find("container") and on_rail(i.drop_position) then loads, box = true, a
  elseif b and b.type:find("container") and on_rail(i.pickup_position) then loads, box = false, b end
  if box then
    local near, nd
    for _, t in pairs(stops) do
      local d = (t.position.x - i.position.x) ^ 2 + (t.position.y - i.position.y) ^ 2
      if d < 3600 and (not nd or d < nd) then near, nd = t, d end
    end
    if near and near.backer_name:find(want, 1, true) then
      local k = near.unit_number .. (loads and "+" or "-")
      local g = by[k] or {name = near.backer_name, p = near.position, loads = loads, seen = {}, n = 0, full = 0, empty = 0, items = {}, arms = {}}
      by[k] = g
      g.arms[i.name] = (g.arms[i.name] or 0) + 1
      if not g.seen[box.unit_number] then
        g.seen[box.unit_number] = true
        g.n = g.n + 1
        local inv = box.get_inventory(defines.inventory.chest)
        if inv.is_empty() then g.empty = g.empty + 1
        else
          local top = inv.get_contents()[1].name
          if not inv.can_insert{name = top, count = 1} then g.full = g.full + 1 end
        end
        for _, c in pairs(inv.get_contents()) do g.items[c.name] = (g.items[c.name] or 0) + c.count end
      end
    end
  end
end
local was = storage.told_stations or {}
local o = {}
for k, g in pairs(by) do
  local items, arms = {}, {}
  local w = was[k]
  local min = w and (game.tick - w.tick) / 3600
  if w then for name in pairs(w.items) do g.items[name] = g.items[name] or 0 end end
  for name, c in pairs(g.items) do
    local d = min and min >= 0.5 and (c - (w.items[name] or 0)) / min
    if c > 0 or d and d ~= 0 then items[#items + 1] = string.format("%s %d%s", name, c, d and string.format("（1 分に %+.0f）", d) or "") end
  end
  for name, c in pairs(g.arms) do arms[#arms + 1] = name .. " " .. c end
  table.sort(items) table.sort(arms)
  o[#o + 1] = string.format("%s (%g, %g) %s: 箱 %d（満杯 %d・空 %d）、%s。腕 %s%s", g.name, g.p.x, g.p.y, g.loads and "列車へ積む" or "列車から降ろす", g.n, g.full, g.empty,
    #items > 0 and table.concat(items, "・") or "中身なし", table.concat(arms, "・"), min and min >= 0.5 and string.format("。%.0f 分前と比べた", min) or "")
  if not min or min >= 0.5 then was[k] = {tick = game.tick, items = g.items} end
end
storage.told_stations = was
table.sort(o)
rcon.print(#o > 0 and table.concat(o, "\n") or "箱のある駅が見つからない")
