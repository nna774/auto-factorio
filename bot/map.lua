local s = game.surfaces[1]
local f = game.forces.player
local status = {}
for k, v in pairs(defines.entity_status) do status[v] = k end

local function pos(p) return {math.floor(p.x * 2 + 0.5) / 2, math.floor(p.y * 2 + 0.5) / 2} end
local function contents(inv)
  local out = {}
  if inv then for _, it in pairs(inv.get_contents()) do out[it.name] = (out[it.name] or 0) + it.count end end
  return out
end
local function belts_of(list)
  local t = {}
  for _, b in pairs(list) do if b.type ~= "entity-ghost" then t[#t + 1] = b end end
  return t
end
local function target_name(p)
  local e = s.find_entities_filtered{position = p, limit = 1, force = "player"}[1]
  return e and e.name or nil
end

local out = {tick = game.tick, entities = {}, belts = {}, resources = {}}
local c = remote.call("claude", "character")
local me = c.surface == s and c.position or game.forces.player.get_spawn_position(s)
out.character = {position = pos(c.position), inventory = contents(c.get_main_inventory())}
out.research = f.current_research and {name = f.current_research.name, progress = f.research_progress} or nil
if f.current_research then
  local t = f.current_research
  local labs, working, rate = 0, 0, 0
  for _, e in pairs(s.find_entities_filtered{force = "player", type = "lab"}) do
    labs = labs + 1
    if e.status == defines.entity_status.working then working = working + 1 end
    rate = rate + 3600 * e.prototype.get_researching_speed() * (1 + f.laboratory_speed_modifier) / t.research_unit_energy
  end
  local packs = {}
  for _, ing in pairs(t.research_unit_ingredients) do packs[#packs + 1] = {name = ing.name, per_min = rate * ing.amount} end
  out.research.labs, out.research.working, out.research.packs = labs, working, packs
end
out.researched = {}
for name, t in pairs(f.technologies) do if t.researched and t.enabled then out.researched[#out.researched + 1] = name end end

for _, e in pairs(s.find_entities_filtered{force = "player"}) do
  if e.type == "transport-belt" or e.type == "underground-belt" or e.type == "splitter" then
    out.belts[#out.belts + 1] = {
      unit = e.unit_number, position = pos(e.position), direction = e.direction, type = e.type,
      ug = e.type == "underground-belt" and e.belt_to_ground_type or nil,
      outputs = (function() local n = {} for _, o in pairs(belts_of(e.belt_neighbours.outputs)) do n[#n + 1] = o.unit_number end return n end)(),
      inputs = #belts_of(e.belt_neighbours.inputs),
      items = (function() local t = {} for i = 1, e.get_max_transport_line_index() do for _, it in pairs(e.get_transport_line(i).get_contents()) do t[it.name] = (t[it.name] or 0) + it.count end end return t end)(),
      lanes = (function() local l = {} for i = 1, 2 do local t = {} for _, it in pairs(e.get_transport_line(i).get_contents()) do t[it.name] = (t[it.name] or 0) + it.count end l[i] = t end return l end)()}
  elseif e.type ~= "character" and e.type ~= "electric-pole" then
    local d = {name = e.name, type = e.type, position = pos(e.position), direction = e.direction,
               status = e.status and status[e.status] or nil, w = e.tile_width, h = e.tile_height}
    if e.burner and e.get_fuel_inventory() then d.fuel = contents(e.get_fuel_inventory()) end
    if e.type == "mining-drill" then
      d.mining = e.mining_target and e.mining_target.name or nil
      d.drop = (e.drop_target and e.drop_target.name) or target_name(e.drop_position)
      local b = s.find_entities_filtered{position = e.drop_position, type = {"transport-belt", "underground-belt", "splitter"}, limit = 1}[1]
      if b then
        d.drop_lanes = {}
        for i = 1, 2 do local t = {} for _, it in pairs(b.get_transport_line(i).get_contents()) do t[it.name] = (t[it.name] or 0) + it.count end d.drop_lanes[i] = t end
      end
    elseif e.type == "furnace" then
      d.output = contents(e.get_output_inventory())
      local src = defines.inventory.crafter_input or defines.inventory.furnace_source
      if src then d.source = contents(e.get_inventory(src)) end
      local rcp = e.get_recipe() or e.previous_recipe
      if rcp then d.recipe = rcp.name or (rcp.object_name and rcp.name) end
    elseif e.type == "assembling-machine" then
      d.recipe = e.get_recipe() and e.get_recipe().name or nil
      if e.get_recipe() then
        d.ingredients = {}
        for _, ing in pairs(e.get_recipe().ingredients) do if ing.type == "item" then d.ingredients[#d.ingredients + 1] = ing.name end end
      end
      d.output = contents(e.get_output_inventory())
    elseif e.type == "inserter" then
      d.pickup = target_name(e.pickup_position)
      d.drop = target_name(e.drop_position)
      if not d.pickup then
        local b = s.find_entities_filtered{position = e.pickup_position, type = {"transport-belt", "underground-belt", "splitter"}, limit = 1}[1]
        d.pickup = b and b.name or nil
      end
      if not d.drop then
        local b = s.find_entities_filtered{position = e.drop_position, type = {"transport-belt", "underground-belt", "splitter"}, limit = 1}[1]
        d.drop = b and b.name or nil
      end
    elseif e.type == "container" then
      d.contents = contents(e.get_inventory(defines.inventory.chest))
    elseif e.type == "lab" then
      d.contents = contents(e.get_inventory(defines.inventory.lab_input))
    end
    out.entities[#out.entities + 1] = d
  end
end
out.poles = s.count_entities_filtered{force = "player", type = "electric-pole"}

out.hoards = {}
for _, e in pairs(s.find_entities_filtered{name = {"passive-provider-chest", "active-provider-chest"}, force = "player"}) do
  local inv = e.get_inventory(defines.inventory.chest)
  if inv.get_bar() > #inv then
    for n, k in pairs(contents(inv)) do if k >= 1000 then out.hoards[#out.hoards + 1] = {name = n, n = k, at = pos(e.position)} end end
  end
end
out.floor = {}
for _, e in pairs(s.find_entities_filtered{type = "item-entity"}) do
  local g = out.floor[e.stack.name] or {n = 0, at = pos(e.position)}
  g.n = g.n + e.stack.count
  out.floor[e.stack.name] = g
end
out.lanes = {}
out.lane_sources = {}
local BELT_TYPES = {"transport-belt", "underground-belt", "splitter"}
local VEC = {[0] = {0, -1}, [4] = {1, 0}, [8] = {0, 1}, [12] = {-1, 0}}
local function line_id(line)
  local o = line.owner
  for i = 1, o.get_max_transport_line_index() do
    if o.get_transport_line(i) == line then return o.unit_number .. ":" .. i end
  end
end
local function lane_at(p)
  local b = s.find_entities_filtered{position = p, type = {"transport-belt", "underground-belt"}, limit = 1}[1]
  if not b then return nil end
  local v = VEC[b.direction]
  if not v then return nil end
  local cr = v[1] * (p.y - b.position.y) - v[2] * (p.x - b.position.x)
  return line_id(b.get_transport_line(cr < 0 and 1 or 2))
end
local function belt_lanes(p)
  local b = s.find_entities_filtered{position = p, type = BELT_TYPES, limit = 1}[1]
  if not b then return nil end
  local t = {}
  for i = 1, b.get_max_transport_line_index() do t[#t + 1] = line_id(b.get_transport_line(i)) end
  return t
end
local function products(rcp)
  local t = {}
  if rcp then for _, pr in pairs(rcp.products) do if pr.type == "item" then t[#t + 1] = pr.name end end end
  return t
end
local lane_done = {}
for _, e in pairs(s.find_entities_filtered{force = "player", type = BELT_TYPES}) do
  for i = 1, e.get_max_transport_line_index() do
    local ln = e.get_transport_line(i)
    local id = line_id(ln)
    if id and not lane_done[id] then
    lane_done[id] = true
    local oe = ln.owner
    local outs = {}
    for _, ol in pairs(ln.output_lines) do local id = line_id(ol) if id then outs[#outs + 1] = id end end
    if e.type == "splitter" and i >= 5 then
      local v = VEC[e.direction]
      for _, nb in pairs(belts_of(e.belt_neighbours.outputs)) do
        local cr = v[1] * (nb.position.y - e.position.y) - v[2] * (nb.position.x - e.position.x)
        local side = nb.type == "transport-belt" and nb.direction ~= e.direction and nb.belt_shape == "straight"
        if (cr > 0) == (i >= 7) and nb.type ~= "splitter" and not side then
          local id2 = line_id(nb.get_transport_line((i - 1) % 2 + 1))
          local dup = false
          for _, o in ipairs(outs) do if o == id2 then dup = true end end
          if id2 and not dup then outs[#outs + 1] = id2 end
        end
      end
    end
    if i <= 2 and e.type ~= "splitter" then
      local nx = belts_of(e.belt_neighbours.outputs)[1]
      if e.type == "underground-belt" and e.belt_to_ground_type == "input" then nx = e.underground_belt_neighbour if nx and nx.type == "entity-ghost" then nx = nil end end
      local side = nx and nx.valid and nx.type == "transport-belt" and nx.direction ~= e.direction and nx.belt_shape == "straight"
      if nx and nx.valid and nx.type ~= "splitter" and not side then
        local id2 = line_id(nx.get_transport_line(i))
        local dup = false
        for _, o in ipairs(outs) do if o == id2 then dup = true end end
        if id2 and not dup then outs[#outs + 1] = id2 end
      end
    end
    local items, count = {}, 0
    for _, it in pairs(ln.get_contents()) do items[#items + 1] = it.name count = count + it.count end
    local ld = {id = id, i = tonumber(id:match(":(%d+)$")), position = pos(oe.position), direction = oe.direction, type = oe.type, outs = outs, items = items, n = count, speed = oe.prototype.belt_speed}
    if oe.type == "splitter" and oe.splitter_filter then
      ld.split_filter = oe.splitter_filter.name
      ld.split_priority = oe.splitter_output_priority
    end
    out.lanes[#out.lanes + 1] = ld
    end
  end
end
for _, e in pairs(s.find_entities_filtered{force = "player", type = {"mining-drill", "inserter"}}) do
  local to = lane_at(e.drop_position)
  if to then
    local src = {kind = e.type, name = e.name, position = pos(e.position), to = to}
    if e.type == "mining-drill" then
      local mt = e.mining_target
      src.items = {}
      if mt then for _, pr in pairs(mt.prototype.mineable_properties.products or {}) do if pr.type == "item" then src.items[#src.items + 1] = pr.name end end end
    else
      local pt = e.pickup_target
      local from = belt_lanes(e.pickup_position)
      if from then
        src.from = from
      elseif pt and (pt.type == "furnace" or pt.type == "assembling-machine") then
        local rcp = pt.get_recipe()
        if not rcp and pt.type == "furnace" and pt.previous_recipe then
          local nm = pt.previous_recipe.name
          if type(nm) ~= "string" and nm then nm = nm.name end
          rcp = nm and prototypes.recipe[nm]
        end
        src.items = products(rcp)
        if #src.items == 0 then for n in pairs(contents(pt.get_output_inventory())) do src.items[#src.items + 1] = n end end
      elseif pt and pt.get_inventory(defines.inventory.chest) then
        src.items = {}
        for n in pairs(contents(pt.get_inventory(defines.inventory.chest))) do src.items[#src.items + 1] = n end
      end
      if e.use_filters then
        local fl = {}
        for k = 1, e.filter_slot_count do local f0 = e.get_filter(k) if f0 then fl[#fl + 1] = f0.name or f0 end end
        if #fl > 0 then src.filter = fl end
      end
    end
    out.lane_sources[#out.lane_sources + 1] = src
  end
end
out.belt_tiles = {}
for _, e in pairs(s.find_entities_filtered{force = "player", type = BELT_TYPES}) do
  local ls = {}
  for i = 1, e.get_max_transport_line_index() do ls[#ls + 1] = line_id(e.get_transport_line(i)) end
  out.belt_tiles[#out.belt_tiles + 1] = {position = pos(e.position), name = e.name, direction = e.direction, lanes = ls}
end
out.links = {}
for _, e in pairs(s.find_entities_filtered{force = "player", type = {"mining-drill", "inserter"}}) do
  local l = {kind = e.type, name = e.name, position = pos(e.position), status = e.status and status[e.status] or nil}
  l.to_lane = lane_at(e.drop_position)
  if not l.to_lane and e.drop_target then l.to_ent, l.to_name = pos(e.drop_target.position), e.drop_target.name end
  if e.type == "mining-drill" then
    local mt = e.mining_target
    l.items = {}
    if mt then for _, pr in pairs(mt.prototype.mineable_properties.products or {}) do if pr.type == "item" then l.items[#l.items + 1] = pr.name end end end
  else
    l.from_lanes = belt_lanes(e.pickup_position)
    if not l.from_lanes and e.pickup_target then l.from_ent, l.from_name = pos(e.pickup_target.position), e.pickup_target.name end
    if e.use_filters then
      local fl = {}
      for k = 1, e.filter_slot_count do local f0 = e.get_filter(k) if f0 then fl[#fl + 1] = f0.name or f0 end end
      if #fl > 0 then l.filter = fl end
    end
  end
  out.links[#out.links + 1] = l
end

out.enemies = {}
local groups = {}
for _, u in pairs(s.find_entities_filtered{force = "enemy", type = "unit"}) do
  local ch = {math.floor(u.position.x / 32), math.floor(u.position.y / 32)}
  local near_c = (u.position.x - me.x) ^ 2 + (u.position.y - me.y) ^ 2 <= 40000
  if (near_c and f.is_chunk_charted(s, ch)) or f.is_chunk_visible(s, ch) then
  local key = math.floor(u.position.x / 32) .. ":" .. math.floor(u.position.y / 32)
  local g = groups[key]
  if not g then g = {n = 0, sx = 0, sy = 0, names = {}} groups[key] = g end
  g.n = g.n + 1 g.sx = g.sx + u.position.x g.sy = g.sy + u.position.y
  g.names[u.name] = (g.names[u.name] or 0) + 1
  end
end
for _, g in pairs(groups) do out.enemies[#out.enemies + 1] = {count = g.n, position = pos({x = g.sx / g.n, y = g.sy / g.n}), names = g.names} end
local fed = {}
for _, i in pairs(s.find_entities_filtered{force = "player", type = "inserter"}) do
  local t = i.drop_target
  if t and t.valid and t.type == "ammo-turret" then fed[t.unit_number] = true end
end
out.hand_turrets = {}
out.low_turrets = {}
for _, t in pairs(s.find_entities_filtered{force = "player", type = "ammo-turret"}) do
  if not fed[t.unit_number] then out.hand_turrets[#out.hand_turrets + 1] = pos(t.position) end
  local k = 0
  for _, x in pairs(t.get_inventory(defines.inventory.turret_ammo).get_contents()) do k = k + x.count end
  if k < 5 and guarded(s, t.position) == "設備" then out.low_turrets[#out.low_turrets + 1] = {position = pos(t.position), ammo = k} end
end
out.wall_ends = {}
do
  local W = {}
  local walls = s.find_entities_filtered{force = "player", type = {"wall", "gate"}}
  for _, w in pairs(walls) do W[math.floor(w.position.x) .. "," .. math.floor(w.position.y)] = true end
  for _, w in pairs(walls) do
    local x, y = math.floor(w.position.x), math.floor(w.position.y)
    local n, water = 0, false
    for dx = -1, 1 do for dy = -1, 1 do
      if (dx ~= 0 or dy ~= 0) then
        if W[(x + dx) .. "," .. (y + dy)] then n = n + 1 end
        if s.get_tile(x + dx, y + dy).collides_with("water_tile") then water = true end
      end
    end end
    if n <= 1 and not water then out.wall_ends[#out.wall_ends + 1] = pos(w.position) end
  end
end
out.bare_walls = {}
for _, w in pairs(s.find_entities_filtered{force = "player", type = {"wall", "gate"}}) do
  if s.count_entities_filtered{force = "player", type = "ammo-turret", position = w.position, radius = 18, limit = 1} == 0 then
    out.bare_walls[#out.bare_walls + 1] = pos(w.position)
  end
end
out.lost = {}
for _, l in pairs(storage.lost or {}) do
  if l.surface == s.name and not s.find_entity(l.name, l.position) and not s.find_entity("entity-ghost", l.position) then
    out.lost[#out.lost + 1] = {name = l.name, position = pos(l.position), direction = l.direction, recipe = l.recipe, filter = l.filter}
  end
end
out.nests = {}
for _, e in pairs(s.find_entities_filtered{force = "enemy", type = {"unit-spawner", "turret"}, position = me, radius = 200}) do
  if f.is_chunk_charted(s, {math.floor(e.position.x / 32), math.floor(e.position.y / 32)}) then
    out.nests[#out.nests + 1] = {name = e.name, position = pos(e.position)}
  end
end

out.base_nests = {}
for _, e in pairs(s.find_entities_filtered{force = "enemy", type = "unit-spawner"}) do
  local p = e.position
  if f.is_chunk_charted(s, {math.floor(p.x / 32), math.floor(p.y / 32)}) then
    local pol = s.get_pollution(p)
    local near = s.find_entities_filtered{force = "player", position = p, radius = 150, type = {"mining-drill", "furnace", "assembling-machine", "lab", "ammo-turret", "radar", "boiler", "generator", "offshore-pump", "container", "solar-panel"}}
    local d = nil
    for _, b in pairs(near) do
      local dd = math.sqrt((b.position.x - p.x) ^ 2 + (b.position.y - p.y) ^ 2)
      if not d or dd < d then d = dd end
    end
    storage.seen_nests = storage.seen_nests or {}
    local seen = storage.seen_nests[e.unit_number]
    local visible = f.is_chunk_visible(s, {math.floor(p.x / 32), math.floor(p.y / 32)})
    if not seen and visible then seen = storage.seen_nests_init and game.tick or 0 storage.seen_nests[e.unit_number] = seen end
    if pol > 0 or d then
      out.base_nests[#out.base_nests + 1] = {name = e.name, position = pos(p), pollution = math.floor(pol), dist = d and math.floor(d) or nil,
        new = seen and seen > 0 and game.tick - seen < 216000 or nil}
    end
  end
end
storage.seen_nests_init = true

local cells = {}
for _, r in pairs(s.find_entities_filtered{type = "resource"}) do
  if f.is_chunk_charted(s, {math.floor(r.position.x / 32), math.floor(r.position.y / 32)}) then
  local key = r.name .. ":" .. math.floor(r.position.x / 16) .. ":" .. math.floor(r.position.y / 16)
  local cell = cells[key]
  if not cell then cell = {name = r.name, cx = math.floor(r.position.x / 16), cy = math.floor(r.position.y / 16), amount = 0, tiles = 0, free = 0, sx = 0, sy = 0, x0 = r.position.x, x1 = r.position.x, y0 = r.position.y, y1 = r.position.y} cells[key] = cell end
  cell.amount = cell.amount + r.amount
  cell.tiles = cell.tiles + 1
  local px, py = r.position.x, r.position.y
  if math.abs(px - me.x) >= 200 or math.abs(py - me.y) >= 200 then cell.far = true
  elseif s.count_entities_filtered{area = {{px - 0.4, py - 0.4}, {px + 0.4, py + 0.4}}, force = "player", limit = 1} == 0 then cell.free = cell.free + 1 end
  cell.x0 = math.min(cell.x0, px) cell.x1 = math.max(cell.x1, px) cell.y0 = math.min(cell.y0, py) cell.y1 = math.max(cell.y1, py)
  cell.sx = cell.sx + r.position.x
  cell.sy = cell.sy + r.position.y
  end
end
for _, cell in pairs(cells) do out.resources[#out.resources + 1] = cell end

out.reactors_no_fuel = {}
for _, e in pairs(s.find_entities_filtered{force = "player", type = "reactor"}) do
  if e.status == defines.entity_status.no_fuel then table.insert(out.reactors_no_fuel, pos(e.position)) end
end
out.power = {}
local seen_net = {}
for _, g in pairs(s.find_entities_filtered{force = "player", type = {"generator", "solar-panel", "burner-generator"}}) do
  local id = g.electric_network_id
  if id then
    local nw = seen_net[id]
    if not nw then
      nw = {id = id, cap = 0, now = 0, gens = 0, solar = 0, boilers_out = 0, at = pos(g.position)}
      seen_net[id] = nw
      out.power[#out.power + 1] = nw
    end
    if g.type == "solar-panel" then
      nw.solar = nw.solar + 1
      local ok, w = pcall(function() return g.prototype.get_max_energy_production(g.quality) end)
      if ok and w then nw.cap = nw.cap + w * 60 * g.surface.solar_power_multiplier end
    else
      nw.gens = nw.gens + 1
      local ok, w = pcall(function() return g.prototype.get_max_power_output(g.quality) end)
      if (g.get_fluid_count() or 0) < 1 and g.type == "generator" then nw.dry = (nw.dry or 0) + 1
      elseif ok and w then nw.cap = nw.cap + w * 60 end
    end
    local ok2, eg = pcall(function() return g.energy_generated_last_tick end)
    if ok2 and eg then nw.now = nw.now + eg * 60 end
  end
end
local coal = game.forces.player.get_item_production_statistics(s)
out.coal = {}
for k, c in pairs({made = "input", used = "output"}) do
  out.coal[k] = coal.get_flow_count{name = "coal", category = c, precision_index = defines.flow_precision_index.ten_minutes}
end
out.boilers = s.count_entities_filtered{force = "player", type = "boiler"}
for _, b in pairs(s.find_entities_filtered{force = "player", type = "boiler"}) do
  if b.status == defines.entity_status.no_fuel then
    out.boilers_no_fuel = out.boilers_no_fuel or {}
    out.boilers_no_fuel[#out.boilers_no_fuel + 1] = pos(b.position)
  end
end

rcon.print(helpers.table_to_json(out))
