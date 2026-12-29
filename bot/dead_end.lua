local s, f = game.surfaces[1], game.forces.player
local AGAIN = 36000
local told = storage.told_dead_end or {}
storage.told_dead_end = told
local into, out = {}, {}
for _, i in pairs(s.find_entities_filtered{type = "inserter", force = f}) do
  local a, b = i.pickup_target, i.drop_target
  if b and b.type == "logistic-container" and b.prototype.logistic_mode == "requester" and a and (a.type == "assembling-machine" or a.type == "furnace") then into[b.unit_number] = {chest = b, from = a} end
  if a and a.type == "logistic-container" then out[a.unit_number] = (out[a.unit_number] or 0) + 1 end
end
local wants = {}
for _, c in pairs(s.find_entities_filtered{type = "logistic-container", force = f}) do
  local p = c.prototype.logistic_mode == "requester" and c.get_requester_point()
  for _, q in pairs(p and p.enabled and p.filters or {}) do
    if q.name and c.get_item_count(q.name) < (q.count or 1) / 2 then wants[q.name] = wants[q.name] or {} table.insert(wants[q.name], c) end
  end
end
local o = {}
for id, x in pairs(into) do
  local made = x.from.get_recipe() and x.from.get_recipe().products[1] or nil
  local n = made and x.chest.get_item_count(made.name) or 0
  if made and n > 0 and x.from.status == defines.entity_status.full_output then
    local lack = {}
    for _, c in pairs(wants[made.name] or {}) do if c.unit_number ~= id then lack[#lack + 1] = string.format("(%g, %g)", c.position.x, c.position.y) end end
    if #lack > 0 or not out[id] then
      if ALWAYS or game.tick - (told[id] or -AGAIN) >= AGAIN then
        if not ALWAYS then told[id] = game.tick end
        o[#o + 1] = string.format("(%g, %g) に %s %d 個%s", x.chest.position.x, x.chest.position.y, made.name, n, #lack > 0 and "。足りずに待っている箱: " .. table.concat(lack, "・", 1, math.min(3, #lack)) or "")
      end
    end
  end
end
if #o > 0 then rcon.print(table.concat(o, "、")) end
