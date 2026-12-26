local f = game.forces.player
local o = {}
for name, planet in pairs(game.planets) do
  local s = planet.surface
  local by = {}
  local function want(item, n, p, who)
    for _, net in pairs(s and s.find_logistic_networks_by_construction_area(p, f) or {}) do
      local k = item .. "/" .. net.network_id
      local b = by[k] or {item = item, n = 0, p = p, who = who, have = net.get_item_count(item)}
      by[k] = b
      b.n = b.n + n
      return
    end
  end
  for _, x in pairs(s and s.find_entities_filtered{type = "item-request-proxy", force = f} or {}) do
    local t = x.proxy_target
    for _, i in pairs(x.item_requests) do want(i.name, i.count, x.position, (t and t.name or "?") .. " に入れる") end
  end
  for _, g in pairs(s and s.find_entities_filtered{name = "entity-ghost", force = f} or {}) do
    local its = g.ghost_prototype.items_to_place_this
    if its and its[1] then want(its[1].name, its[1].count or 1, g.position, "建てる") end
  end
  for _, e in pairs(s and s.find_entities_filtered{to_be_upgraded = true, force = f} or {}) do
    local t = e.get_upgrade_target()
    local its = t and t.items_to_place_this
    if its and its[1] then want(its[1].name, 1, e.position, "置き換える") end
  end
  for _, b in pairs(by) do
    if b.have < b.n then
      o[#o + 1] = string.format("%s%s %d 個（%s。倉庫に %d 個、例 (%g, %g)）", name == "nauvis" and "" or name .. " の ", b.item, b.n, b.who, b.have, b.p.x, b.p.y)
    end
  end
end
table.sort(o)
rcon.print(table.concat(o, "、"))
