local s = game.surfaces[1]
local f = game.forces.player
local names = {}
for k, v in pairs(defines.entity_status) do names[v] = k end
local function pos(p) return {math.floor(p.x * 2 + 0.5) / 2, math.floor(p.y * 2 + 0.5) / 2} end
local out = {machines = {}, recipes = {}, flow = {}}
local function parts(t)
  local o = {}
  for _, x in pairs(t) do o[#o + 1] = {name = x.name, type = x.type, amount = (x.amount or ((x.amount_min or 0) + (x.amount_max or 0)) / 2) * (x.probability or 1)} end
  return o
end
local tally = storage.tally or {now = {}, before = {}}
for _, e in pairs(s.find_entities_filtered{force = "player", type = {"assembling-machine", "furnace", "mining-drill", "lab"}}) do
  local d = {name = e.name, type = e.type, position = pos(e.position), status = names[e.status] or "-", seen = {}, have = {}}
  for _, w in pairs({tally.now, tally.before}) do
    for st, n in pairs(w[e.unit_number] or {}) do local k = names[st] or "-" d.seen[k] = (d.seen[k] or 0) + n end
  end
  if e.type == "mining-drill" then
    local mt = e.mining_target
    if mt then
      local mp = mt.prototype.mineable_properties
      d.speed = e.prototype.mining_speed * (1 + e.speed_bonus) / mp.mining_time * 60 * (1 + f.mining_drill_productivity_bonus)
      if mt.prototype.infinite_resource then d.speed = d.speed * mt.amount / mt.prototype.normal_resource_amount end
      d.products = parts(mp.products or {})
    end
  elseif e.type == "lab" then
    for _, it in pairs(e.get_inventory(defines.inventory.lab_input).get_contents()) do d.have[it.name] = it.count end
  else
    local rc = e.get_recipe()
    if not rc and e.type == "furnace" and e.previous_recipe then
      local nm = e.previous_recipe.name
      if type(nm) ~= "string" and nm then nm = nm.name end
      rc = nm and f.recipes[nm]
    end
    if rc then
      d.recipe = rc.name
      d.speed = e.crafting_speed * 60 / rc.energy
      out.recipes[rc.name] = {ingredients = parts(rc.ingredients), products = parts(rc.products), energy = rc.energy}
    end
    local inv = e.get_inventory(defines.inventory.crafter_input or defines.inventory.assembling_machine_input)
    if inv then for _, it in pairs(inv.get_contents()) do d.have[it.name] = it.count end end
    for fl, n in pairs(e.get_fluid_contents()) do d.have[fl] = n end
  end
  out.machines[#out.machines + 1] = d
end
for _, st in pairs({f.get_item_production_statistics(s), f.get_fluid_production_statistics(s)}) do
  for _, way in pairs({"input", "output"}) do
    for n in pairs(way == "input" and st.input_counts or st.output_counts) do
      out.flow[n] = out.flow[n] or {}
      out.flow[n][way] = st.get_flow_count{name = n, category = way, precision_index = defines.flow_precision_index.ten_minutes}
    end
  end
end
local t = f.current_research
if t then
  out.research = {name = t.name, packs = {}}
  for _, ing in pairs(t.research_unit_ingredients) do
    out.research.packs[#out.research.packs + 1] = {name = ing.name, amount = ing.amount}
  end
  for _, e in pairs(s.find_entities_filtered{force = "player", type = "lab", limit = 1}) do
    out.research.speed = 3600 * e.prototype.get_researching_speed() * (1 + f.laboratory_speed_modifier) / t.research_unit_energy
  end
end
rcon.print(helpers.table_to_json(out))
