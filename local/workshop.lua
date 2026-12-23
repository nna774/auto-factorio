local c, f, s = remote.call("claude", "character"), game.forces.player, game.surfaces[1]
local r = prototypes.recipe[ITEM]
if not r then return rcon.print("NG " .. ITEM .. " という品はない") end
if not f.recipes[ITEM].enabled then return rcon.print("NG " .. ITEM .. " はまだ研究で解けていない") end
for _, i in pairs(r.ingredients) do
  if i.type == "fluid" then return rcon.print("NG " .. ITEM .. " には " .. i.name .. "（液体）が要るので、箱の工場では作れない") end
end
local function can(name)
  for _, k in pairs(r.categories) do if prototypes.entity[name].crafting_categories[k] then return true end end
end
local machine = can("assembling-machine-2") and "assembling-machine-2" or can("stone-furnace") and "stone-furnace"
if not machine then return rcon.print("NG " .. ITEM .. " は組立機でもかまどでも作れない") end
local furnace = machine == "stone-furnace"
local poles = {}
for _, p in pairs(s.find_entities_filtered{position = AT, radius = 75, type = "electric-pole", force = f}) do
  if p.electric_network_id then poles[#poles + 1] = {p.position.x, p.position.y, p.prototype.get_supply_area_distance(p.quality)} end
end
local function lit(x, y)
  for _, p in pairs(poles) do if math.abs(p[1] - x) < p[3] and math.abs(p[2] - y) < p[3] then return true end end
end
local function free(name, x, y)
  return s.count_entities_filtered{area = {{x - 0.4, y - 0.4}, {x + 0.4, y + 0.4}}, type = "character", invert = true} == 0
    and s.can_place_entity{name = name, position = {x, y}, direction = 0, force = f, build_check_type = defines.build_check_type.manual}
end
local best
for dx = -50, 50 do for dy = -50, 50 do
  local d = dx * dx + dy * dy
  if not best or d < best.d then
    local x, y = math.floor(AT[1]) + dx + 0.5, math.floor(AT[2]) + dy + 0.5
    local mx, my, up, down = x, y, 2, 2
    if furnace then mx, my, down = x + 0.5, y + 0.5, 2 end
    local ok = lit(x, y - 2) and lit(x, y + down) and (furnace or lit(x, y))
      and free("inserter", x, y - 2 + (furnace and 1 or 0)) and free("wooden-chest", x, y - 3 + (furnace and 1 or 0))
      and free("inserter", x, y + down) and free("wooden-chest", x, y + down + 1)
      and s.can_place_entity{name = machine, position = {mx, my}, force = f, build_check_type = defines.build_check_type.manual}
      and s.count_entities_filtered{area = {{x - 1.4, y - 1.4}, {x + 1.4, y + 1.4}}, type = {"character", "resource"}, invert = true} == 0
    if ok then best = {d = d, x = x, y = y, mx = mx, my = my, top = furnace and 1 or 0, down = down} end
  end
end end
if not best then return rcon.print("NG その近くに、電気の届く空き地がない。電柱のある別の場所を選ぶ") end
local need = {}
for _, i in pairs(r.ingredients) do need[#need + 1] = {name = i.name, n = i.amount, have = c.get_item_count(i.name)} end
rcon.print(helpers.table_to_json{machine = machine, x = best.x, y = best.y, mx = best.mx, my = best.my, top = best.top, down = best.down, need = need})
