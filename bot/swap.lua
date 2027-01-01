local a = helpers.json_to_table(ARGS)
local s = game.surfaces[1]
local old, new = prototypes.entity[a.old], prototypes.entity[a.new]
if not old or not new or not prototypes.item[a.new] then rcon.print(helpers.table_to_json({error = "その名前の機械はない: " .. a.old .. " / " .. a.new})) return end
if not old.fast_replaceable_group or old.fast_replaceable_group ~= new.fast_replaceable_group then rcon.print(helpers.table_to_json({error = a.old .. " は " .. a.new .. " に置き換えられない"})) return end
local out, recipes = {}, {}
for _, e in pairs(s.find_entities_filtered{name = a.old, force = "player", area = {{a.x1, a.y1}, {a.x2, a.y2}}}) do
  local r = e.type == "assembling-machine" and e.get_recipe()
  out[#out + 1] = {x = e.position.x, y = e.position.y, dir = e.direction, recipe = r and r.name or nil}
  local k = r and r.name or "レシピなし"
  recipes[k] = (recipes[k] or 0) + 1
end
if #out == 0 then rcon.print(helpers.table_to_json({error = "その範囲に " .. a.old .. " はない"})) return end
table.sort(out, function(p, q) if p.y ~= q.y then return p.y < q.y end return p.x < q.x end)
local c = remote.call("claude", "character")
local net = s.find_logistic_network_by_position({out[1].x, out[1].y}, "player")
rcon.print(helpers.table_to_json({found = out, recipes = recipes, held = c and c.get_item_count(a.new) or 0, stored = net and net.get_item_count(a.new) or 0}))
