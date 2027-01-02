local s, f = game.surfaces[1], game.forces.player
local belts = s.find_entities_filtered{type = {"transport-belt", "underground-belt", "splitter"}, force = f}
local N = {}
local function rate(e) return e.prototype.belt_speed * 480 end
for _, e in pairs(belts) do N[e.unit_number] = {e = e, v = rate(e), ins = {}, outs = {}, src = 0, cap = 0} end
local function link(a, b, side)
  local x, y = N[a.unit_number], N[b.unit_number]
  if x and y then y.ins[#y.ins + 1] = {n = x, side = side} x.outs[#x.outs + 1] = y end
end
for _, n in pairs(N) do
  local e = n.e
  local inp = e.belt_neighbours.inputs
  local curve = e.type == "transport-belt" and #inp == 1
  for _, i in pairs(inp) do link(i, e, not curve and i.direction ~= e.direction) end
  if e.type == "underground-belt" and e.belt_to_ground_type == "output" then
    local u = e.underground_belt_neighbour if u then link(u, e, false) end
  end
end
local function feed(target, r)
  local n = target and N[target.unit_number]
  if n then n.src = n.src + r end
end
for _, i in pairs(s.find_entities_filtered{type = "inserter", force = f}) do
  if i.drop_target then
    feed(i.drop_target, i.prototype.get_inserter_rotation_speed(i.quality) * 60 * math.max(1, i.inserter_target_pickup_count or 1))
  end
end
for _, d in pairs(s.find_entities_filtered{type = "mining-drill", force = f}) do
  if d.drop_target then
    feed(d.drop_target, d.prototype.mining_speed * (1 + d.speed_bonus) * (1 + f.mining_drill_productivity_bonus + d.productivity_bonus))
  end
end
local queue, first, last, waiting = {}, 1, 0, {}
local function push(n) if not waiting[n] then waiting[n] = true last = last + 1 queue[last] = n end end
for _, n in pairs(N) do push(n) end
while first <= last do
  local n = queue[first]
  queue[first] = nil
  first = first + 1
  waiting[n] = nil
  local sum = n.src
  for _, i in pairs(n.ins) do sum = sum + math.min(i.n.cap, i.side and n.v / 2 or n.v) end
  local cap = math.min(sum, n.v)
  if cap > n.cap + 0.01 then
    n.cap = cap
    for _, o in pairs(n.outs) do push(o) end
  end
end
local tiers = {}
for name, p in pairs(prototypes.get_entity_filtered{{filter = "type", type = "transport-belt"}}) do tiers[#tiers + 1] = {name, p.belt_speed * 480} end
table.sort(tiers, function(a, b) return a[2] < b[2] end)
local function lower(v)
  local r
  for _, t in ipairs(tiers) do if t[2] < v - 0.01 then r = t end end
  return r
end
local function runs(test)
  local seen, out = {}, {}
  for _, n in pairs(N) do
    if test[n] and not seen[n] then
      local stack, group = {n}, {}
      seen[n] = true
      while #stack > 0 do
        local x = table.remove(stack)
        group[#group + 1] = x
        for _, o in pairs(x.outs) do if test[o] and not seen[o] then seen[o] = true stack[#stack + 1] = o end end
        for _, i in pairs(x.ins) do if test[i.n] and not seen[i.n] then seen[i.n] = true stack[#stack + 1] = i.n end end
      end
      out[#out + 1] = group
    end
  end
  table.sort(out, function(a, b) return #a > #b end)
  return out
end
local reach = {}
for _, p in pairs(prototypes.get_entity_filtered{{filter = "type", type = "underground-belt"}}) do reach[p.belt_speed * 480] = p.max_underground_distance end
local function far(e, v)
  if e.type ~= "underground-belt" then return false end
  local u = e.underground_belt_neighbour
  return u and reach[v] and math.abs(u.position.x - e.position.x) + math.abs(u.position.y - e.position.y) > reach[v]
end
local wasted, narrow = {}, {}
for _, n in pairs(N) do
  local t = lower(n.v)
  if t and n.cap > 0 and n.cap <= t[2] + 0.01 and not far(n.e, t[2]) then wasted[n] = true end
  local out, slow = 0, nil
  for _, o in pairs(n.outs) do out = out + o.v if o.v < n.v - 0.01 then slow = o end end
  if slow and n.cap > out + 0.01 then
    local last, steps = slow, 1
    while #last.outs == 1 and last.outs[1].v < slow.v + 0.01 and steps < 200 do last = last.outs[1] steps = steps + 1 end
    for _, o in pairs(last.outs) do if o.v > slow.v + 0.01 then narrow[slow] = n.cap end end
  end
end
local function at(n) return string.format("(%g, %g)", n.e.position.x, n.e.position.y) end
local r = {wasted = {}, narrow = {}, fast = 0}
for _, n in pairs(N) do if lower(n.v) then r.fast = r.fast + 1 end end
for _, g in ipairs(runs(wasted)) do
  local head, tail, cap, name, cells = nil, nil, 0, nil, {}
  for _, n in pairs(g) do
    local up, down = true, true
    for _, i in pairs(n.ins) do if wasted[i.n] then up = false end end
    for _, o in pairs(n.outs) do if wasted[o] then down = false end end
    if up then head = head or n end
    if down then tail = tail or n end
    cap = math.max(cap, n.cap)
    if n.e.type == "transport-belt" or not name then name = n.e.name end
    cells[#cells + 1] = {n.e.position.x, n.e.position.y}
  end
  r.wasted[#r.wasted + 1] = {name = name, cells = cells, count = #g, from = at(head or g[1]), to = at(tail or g[#g]), cap = math.floor(cap * 60)}
end
for n, come in pairs(narrow) do r.narrow[#r.narrow + 1] = {name = n.e.name, at = at(n), carry = math.floor(n.v * 60), come = math.floor(come * 60)} end
rcon.print(helpers.table_to_json(r))
