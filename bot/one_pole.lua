local s = game.surfaces[1]
local hit = {}
for _, l in pairs(storage.lost or {}) do
  if l.surface == s.name then hit[math.floor(l.position.x / 32) .. "," .. math.floor(l.position.y / 32)] = true end
end
local function raided(p)
  local x, y = math.floor(p.x / 32), math.floor(p.y / 32)
  for dx = -1, 1 do for dy = -1, 1 do if hit[(x + dx) .. "," .. (y + dy)] then return true end end end
end
local by = {}
for _, t in pairs(s.find_entities_filtered{type = "electric-turret", force = "player"}) do
  if raided(t.position) then
    local only, n = nil, 0
    local b = t.bounding_box
    for _, p in pairs(s.find_entities_filtered{type = "electric-pole", position = t.position, radius = 14, force = "player"}) do
      local d = p.prototype.get_supply_area_distance(p.quality)
      if p.position.x + d > b.left_top.x and p.position.x - d < b.right_bottom.x and p.position.y + d > b.left_top.y and p.position.y - d < b.right_bottom.y then n = n + 1 only = p end
    end
    if n == 1 then
      local g = by[only.unit_number] or {n = 0, p = only.position}
      by[only.unit_number] = g
      g.n = g.n + 1
    end
  end
end
local l = {}
for _, g in pairs(by) do if g.n >= 3 then l[#l + 1] = g end end
table.sort(l, function(a, b) return a.n > b.n end)
if #l > 0 then
  local o = {}
  for i = 1, math.min(10, #l) do o[i] = string.format("(%g, %g) %d 台", l[i].p.x, l[i].p.y, l[i].n) end
  rcon.print("壊されたことのある所で、電柱 1 本が倒れると止まるレーザー（電柱の位置と台数。別の電柱でも覆う）: " .. table.concat(o, "、") .. (#l > 10 and " ほか " .. #l - 10 .. " か所" or ""))
end
