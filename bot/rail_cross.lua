local s, f = game.surfaces[1], game.forces.player
local AGAIN = 36000
local told = storage.told_rail_cross or {}
storage.told_rail_cross = told
local stops = {}
for _, e in pairs(s.find_entities_filtered{type = "train-stop", force = f}) do
  if e.connected_rail then stops[e.backer_name] = e.connected_rail end
end
local function ends(t)
  local out = {}
  for _, r in pairs(t.schedule and t.schedule.records or {}) do if r.station and stops[r.station] then out[#out + 1] = r.station end end
  return out
end
local function path(a, b)
  local prev, queue, i = {[a.unit_number] = a}, {a}, 1
  while queue[i] and queue[i] ~= b do
    local r = queue[i]
    i = i + 1
    for _, d in pairs{0, 1} do
      for _, c in pairs{0, 1, 2} do
        local o = r.get_connected_rail{rail_direction = d, rail_connection_direction = c}
        if o and not prev[o.unit_number] then prev[o.unit_number] = r queue[#queue + 1] = o end
      end
    end
  end
  local out, r = {}, b
  while r and prev[r.unit_number] do
    out[#out + 1] = r
    if r == a then break end
    r = prev[r.unit_number]
  end
  return out
end
local function meet(a, b)
  local at = {}
  for _, x in pairs(a) do
    for _, y in pairs(b) do
      if (x.position.x - y.position.x) ^ 2 + (x.position.y - y.position.y) ^ 2 <= 9 and x.is_rail_in_same_rail_block_as(y) then
        local near = false
        for _, q in pairs(at) do if (q.x - x.position.x) ^ 2 + (q.y - x.position.y) ^ 2 < 400 then near = true end end
        if not near then at[#at + 1] = x.position end
      end
    end
  end
  return at
end
local L = {}
for _, t in pairs(game.train_manager.get_trains{surface = s, force = f}) do
  local e = ends(t)
  if #e >= 2 then L[#L + 1] = {id = t.id, e = e} end
end
local o = {}
for i, a in ipairs(L) do
  for j = i + 1, #L do
    local b = L[j]
    local key = a.id .. "/" .. b.id
    if ALWAYS or game.tick - (told[key] or -AGAIN) >= AGAIN then
      local shared = false
      for _, x in pairs(a.e) do for _, y in pairs(b.e) do if x == y then shared = false goto skip elseif stops[x].is_rail_in_same_rail_block_as(stops[y]) then shared = true end end end
      local at = shared and meet(path(stops[a.e[1]], stops[a.e[2]]), path(stops[b.e[1]], stops[b.e[2]])) or {}
      if #at > 0 then
        if not ALWAYS then told[key] = game.tick end
        local p = {}
        for _, q in pairs(at) do p[#p + 1] = string.format("(%g, %g)", q.x, q.y) end
        o[#o + 1] = string.format("%s で、列車 %d（%s）と列車 %d（%s）", table.concat(p, "・"), a.id, table.concat(a.e, "・"), b.id, table.concat(b.e, "・"))
      end
      ::skip::
    end
  end
end
rcon.print(table.concat(o, "、"))
