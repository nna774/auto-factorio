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
local function target_name(p)
  local e = s.find_entities_filtered{position = p, limit = 1, force = "player"}[1]
  return e and e.name or nil
end

local out = {tick = game.tick, entities = {}, belts = {}, resources = {}}
local c = remote.call("claude", "character")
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
      outputs = (function() local n = {} for _, o in pairs(e.belt_neighbours.outputs) do n[#n + 1] = o.unit_number end return n end)(),
      inputs = #e.belt_neighbours.inputs,
      items = (function() local t = {} for i = 1, e.get_max_transport_line_index() do for _, it in pairs(e.get_transport_line(i).get_contents()) do t[it.name] = (t[it.name] or 0) + it.count end end return t end)(),
      lanes = (function() local l = {} for i = 1, 2 do local t = {} for _, it in pairs(e.get_transport_line(i).get_contents()) do t[it.name] = (t[it.name] or 0) + it.count end l[i] = t end return l end)()}
  elseif e.type ~= "character" and e.type ~= "electric-pole" then
    local d = {name = e.name, type = e.type, position = pos(e.position), direction = e.direction,
               status = e.status and status[e.status] or nil}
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

out.enemies = {}
local groups = {}
for _, u in pairs(s.find_entities_filtered{force = "enemy", type = "unit"}) do
  local ch = {math.floor(u.position.x / 32), math.floor(u.position.y / 32)}
  local near_c = (u.position.x - c.position.x) ^ 2 + (u.position.y - c.position.y) ^ 2 <= 40000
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
for _, t in pairs(s.find_entities_filtered{force = "player", type = "ammo-turret"}) do
  if not fed[t.unit_number] then out.hand_turrets[#out.hand_turrets + 1] = pos(t.position) end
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
  if not s.find_entity(l.name, l.position) and not s.find_entity("entity-ghost", l.position) then
    out.lost[#out.lost + 1] = {name = l.name, position = pos(l.position), direction = l.direction, recipe = l.recipe, filter = l.filter}
  end
end
out.nests = {}
for _, e in pairs(s.find_entities_filtered{force = "enemy", type = {"unit-spawner", "turret"}, position = c.position, radius = 200}) do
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
for _, r in pairs(s.find_entities_filtered{type = "resource", position = c.position, radius = 200}) do
  if f.is_chunk_charted(s, {math.floor(r.position.x / 32), math.floor(r.position.y / 32)}) then
  local key = r.name .. ":" .. math.floor(r.position.x / 16) .. ":" .. math.floor(r.position.y / 16)
  local cell = cells[key]
  if not cell then cell = {name = r.name, cx = math.floor(r.position.x / 16), cy = math.floor(r.position.y / 16), amount = 0, tiles = 0, free = 0, sx = 0, sy = 0, x0 = r.position.x, x1 = r.position.x, y0 = r.position.y, y1 = r.position.y} cells[key] = cell end
  cell.amount = cell.amount + r.amount
  cell.tiles = cell.tiles + 1
  local px, py = r.position.x, r.position.y
  if s.count_entities_filtered{area = {{px - 0.4, py - 0.4}, {px + 0.4, py + 0.4}}, force = "player", limit = 1} == 0 then cell.free = cell.free + 1 end
  cell.x0 = math.min(cell.x0, px) cell.x1 = math.max(cell.x1, px) cell.y0 = math.min(cell.y0, py) cell.y1 = math.max(cell.y1, py)
  cell.sx = cell.sx + r.position.x
  cell.sy = cell.sy + r.position.y
  end
end
for _, cell in pairs(cells) do out.resources[#out.resources + 1] = cell end

rcon.print(helpers.table_to_json(out))
