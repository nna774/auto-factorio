local s = game.surfaces[1]
local f = game.forces.player
if s.name ~= "nauvis" then return end
if not ALWAYS and game.tick - (storage.told_clean or -1e9) < 108000 then return end
local groups = {}
for _, e in pairs(s.find_entities_filtered{force = "enemy", type = {"unit-spawner", "turret"}}) do
  local p = e.position
  if f.is_chunk_charted(s, {math.floor(p.x / 32), math.floor(p.y / 32)}) then
    local g
    for _, c in pairs(groups) do if (c.x - p.x) ^ 2 + (c.y - p.y) ^ 2 < 2500 then g = c break end end
    if not g then g = {x = p.x, y = p.y, sx = 0, sy = 0, n = 0, worms = {}, w = 0, dirt = 0} groups[#groups + 1] = g end
    g.dirt = math.max(g.dirt, s.get_pollution(p))
    if e.type == "unit-spawner" then
      g.n, g.sx, g.sy = g.n + 1, g.sx + p.x, g.sy + p.y
    else
      g.w = g.w + 1
      local size = e.name:match("^(%a+)%-worm") or e.name
      g.worms[size] = (g.worms[size] or 0) + 1
    end
  end
end
local own = s.find_entities_filtered{force = f, type = {"mining-drill", "furnace", "assembling-machine", "boiler", "reactor", "electric-turret", "ammo-turret"}}
local list, left = {}, {}
for _, g in pairs(groups) do
  if ALWAYS and g.n == 0 then
    local d = 1e9
    for _, e in pairs(own) do d = math.min(d, math.sqrt((e.position.x - g.x) ^ 2 + (e.position.y - g.y) ^ 2)) end
    if d < 200 then left[#left + 1] = {d = d, text = string.format("(%.0f, %.0f) %d 匹・設備まで %d マス", g.x, g.y, g.w, d)} end
  end
  if g.n > 0 and g.dirt >= 1 then
    g.x, g.y, g.d = g.sx / g.n, g.sy / g.n, 1e9
    for _, e in pairs(own) do g.d = math.min(g.d, math.sqrt((e.position.x - g.x) ^ 2 + (e.position.y - g.y) ^ 2)) end
    if g.d < 200 then list[#list + 1] = g end
  end
end
if #left > 0 then
  table.sort(left, function(a, b) return a.d < b.d end)
  local t = {}
  for i = 1, math.min(6, #left) do t[i] = left[i].text end
  rcon.print("巣がなく、ワームだけ残っている所 " .. #left .. " か所: " .. table.concat(t, "、"))
end
if #list == 0 then return end
if not ALWAYS then storage.told_clean = game.tick end
table.sort(list, function(a, b) return a.dirt > b.dirt end)
local SIZE = {{"behemoth", "特大"}, {"big", "大"}, {"medium", "中"}, {"small", "小"}}
local o = {}
for i = 1, math.min(6, #list) do
  local g, w = list[i], {}
  for _, k in ipairs(SIZE) do if g.worms[k[1]] then w[#w + 1] = k[2] .. g.worms[k[1]] end end
  o[#o + 1] = string.format("(%.0f, %.0f) 巣 %d・ワーム %s・汚染 %d・設備まで %d マス・%s", g.x, g.y, g.n, #w > 0 and table.concat(w, "") or "0", g.dirt, g.d,
    g.n <= 3 and (g.worms.medium or 0) + (g.worms.big or 0) + (g.worms.behemoth or 0) <= 2 and "戦車で落とせる" or "レーザーの前線が要る")
end
rcon.print("汚染が届いて群れを出し続けている巣 " .. #list .. " か所（汚染の濃い順）: " .. table.concat(o, "、"))
