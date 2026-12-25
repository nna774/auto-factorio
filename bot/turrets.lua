local s = game.surfaces[1]
local fed, groups, names = {}, {}, {["ammo-turret"] = "弾", ["electric-turret"] = "レーザー", ["fluid-turret"] = "火炎"}
for _, i in pairs(s.find_entities_filtered{force = "player", type = "inserter"}) do
  local t = i.drop_target
  if t and t.type == "ammo-turret" then fed[t.unit_number] = true end
end
local reach = {}
local function power(p)
  for _, e in pairs(s.find_entities_filtered{type = "electric-pole", position = p, radius = 12, force = "player"}) do
    local d = e.prototype.get_supply_area_distance(e.quality) + 1
    if math.abs(e.position.x - p.x) < d and math.abs(e.position.y - p.y) < d then return true end
  end
  return false
end
for _, t in pairs(s.find_entities_filtered{force = "player", type = {"ammo-turret", "electric-turret", "fluid-turret"}}) do
  local nets = s.find_logistic_networks_by_construction_area(t.position, "player")
  local n = 0
  if t.type == "ammo-turret" then for _, x in pairs(t.get_inventory(defines.inventory.turret_ammo).get_contents()) do n = n + x.count end end
  local hand = t.type == "ammo-turret" and not fed[t.unit_number]
  if hand or #nets == 0 then
    local g
    for _, o in pairs(groups) do
      if math.abs(o.x - t.position.x) <= 25 and math.abs(o.y - t.position.y) <= 25 then g = o break end
    end
    if not g then g = {x = t.position.x, y = t.position.y, hand = 0, sum = 0, kills = 0, dark = 0, out = 0, all = 0, low = {}} groups[#groups + 1] = g end
    g.all = g.all + 1 g.kills = g.kills + t.kills
    if #nets == 0 then g.out = g.out + 1 end
    if hand then
      g.hand = g.hand + 1 g.sum = g.sum + n
      if not power(t.position) then g.dark = g.dark + 1 end
      if n < 10 then g.low[#g.low + 1] = {n, string.format("(%g, %g) 弾%d", t.position.x, t.position.y, n)} end
    end
  end
end
table.sort(groups, function(a, b) if (a.out > 0) ~= (b.out > 0) then return a.out > 0 end return a.kills > b.kills end)
local out, hand, far, more, alone = {}, 0, 0, 0, {}
for _, g in pairs(groups) do
  local guards = guarded(s, {g.x, g.y})
  if guards ~= "設備" then alone[#alone + 1] = string.format("(%g, %g) %d 台%s", g.x, g.y, g.all, guards and "（レーダーだけ）" or "") goto next end
  hand = hand + g.hand far = far + g.out
  table.sort(g.low, function(a, b) return a[1] < b[1] end)
  local low = {}
  for i = 1, math.min(4, #g.low) do low[i] = g.low[i][2] end
  if #out >= 15 then more = more + 1 else out[#out + 1] = string.format("(%g, %g) のあたり: 倒した数 %d", g.x, g.y, g.kills)
    .. (g.hand > 0 and string.format("、手で弾を入れる %d 台（弾は平均 %d）", g.hand, math.floor(g.sum / g.hand)) or "")
    .. (g.dark > 0 and string.format("、うち %d 台は電気が来ていない", g.dark) or "")
    .. (g.out > 0 and string.format("、【壊れてもロボットが直せない %d 台】", g.out) or "")
    .. (#low > 0 and "、少ない: " .. table.concat(low, " ") or "") end
  ::next::
end
rcon.print(string.format("手で弾を入れるタレット %d 台、ロボットの建設の範囲の外 %d 台。直せない所・倒した数の多い所から", hand, far))
rcon.print(table.concat(out, "\n") .. (more > 0 and "\nほか " .. more .. " か所" or ""))
if #alone > 0 then rcon.print("60 マス以内に守る設備がない（弾の補給も直しもしなくてよい。通りがかりに拾う）: " .. table.concat(alone, "、")) end
