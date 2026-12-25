local WAIT = 1800
local KINDS = {["generator"] = true, ["assembling-machine"] = true, ["furnace"] = true, ["mining-drill"] = true, ["boiler"] = true, ["lab"] = true, ["roboport"] = true, ["beacon"] = true}
local watch = storage.idle_built or {}
for _, q in pairs(helpers.json_to_table(ASKED)) do
  local p = q.position
  local x, y = p.x or p[1], p.y or p[2]
  local proto = prototypes.entity[q.name]
  if proto and KINDS[proto.type] then
    local at = game.surfaces[1].name .. " " .. x .. " " .. y
    watch[at] = {name = q.name, x = x, y = y, s = game.surfaces[1].name, recipe = q.recipe}
  end
end
local says = {}
for k, v in pairs(defines.entity_status) do says[v] = k end
local STUCK = {no_power = "電気がない", low_power = "電気が足りない", no_input_fluid = "液体や蒸気が来ない", fluid_ingredient_shortage = "液体が足りない", item_ingredient_shortage = "材料が来ない", no_ingredients = "材料が来ない", no_fuel = "燃料がない", no_recipe = "レシピがない", missing_required_fluid = "液体が来ない", no_minable_resources = "掘る物がない"}
local by, order = {}, {}
local function add(why, m)
  if not by[why] then by[why] = {} order[#order + 1] = why end
  by[why][#by[why] + 1] = string.format("%s (%g, %g)", m.name, m.x, m.y)
end
for at, m in pairs(watch) do
  local s = game.surfaces[m.s]
  local e = s and s.find_entities_filtered{name = m.name, position = {m.x, m.y}, radius = 0.8, limit = 1}[1]
  if e then
    m.built = m.built or game.tick
    if game.tick - m.built >= WAIT then
      watch[at] = nil
      local got = e.type == "assembling-machine" and e.get_recipe()
      if m.recipe and (not got or got.name ~= m.recipe) then
        add("頼んだレシピと違う（" .. (got and got.name or "なし") .. "、頼んだのは " .. m.recipe .. "）", m)
      elseif e.type == "generator" and e.get_fluid_count() < 1 then
        add("蒸気が来ない", m)
      else
        local why = STUCK[says[e.status] or ""]
        if why then add(why, m) end
      end
    end
  elseif not s or not s.find_entities_filtered{name = "entity-ghost", ghost_name = m.name, position = {m.x, m.y}, radius = 0.8, limit = 1}[1] then
    m.gone = m.gone or game.tick
    if game.tick - m.gone > 36000 then watch[at] = nil end
  end
end
storage.idle_built = watch
local o = {}
for _, why in ipairs(order) do
  local l = by[why]
  o[#o + 1] = why .. ": " .. table.concat(l, "、", 1, math.min(4, #l)) .. (#l > 4 and " ほか " .. #l - 4 .. " 台" or "")
end
if #o > 0 then rcon.print("ロボットに建ててもらって 30 秒たつのに、動いていない。" .. table.concat(o, "。")) end
