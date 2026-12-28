local s = game.surfaces[1]
local f = game.forces.player
local CELL = 24
local cells = {}
for _, e in pairs(s.find_entities_filtered{force = f, type = {"mining-drill", "furnace", "assembling-machine", "lab", "roboport", "boiler", "generator", "reactor", "rocket-silo", "solar-panel", "accumulator"}}) do
  local k = math.floor(e.position.x / CELL) .. "," .. math.floor(e.position.y / CELL)
  local c = cells[k] or {n = 0, x = 0, y = 0, names = {}}
  cells[k] = c
  c.n, c.x, c.y = c.n + 1, c.x + e.position.x, c.y + e.position.y
  c.names[e.name] = (c.names[e.name] or 0) + 1
end
local list, turrets, nests = {}, {}, {}
for _, c in pairs(cells) do c.x, c.y = c.x / c.n, c.y / c.n list[#list + 1] = c end
if #list == 0 then rcon.print("守る設備がない") return end
for _, t in pairs(s.find_entities_filtered{force = f, type = {"ammo-turret", "electric-turret", "fluid-turret"}}) do
  local ok = t.type == "fluid-turret" or t.type == "electric-turret" and t.energy > 0 or t.type == "ammo-turret" and not t.get_inventory(defines.inventory.turret_ammo).is_empty()
  turrets[#turrets + 1] = {x = t.position.x, y = t.position.y, kind = t.type == "ammo-turret" and "gun" or "laser", ok = ok}
end
for _, e in pairs(s.find_entities_filtered{force = "enemy", type = "unit-spawner"}) do
  if f.is_chunk_charted(s, {math.floor(e.position.x / 32), math.floor(e.position.y / 32)}) then nests[#nests + 1] = e.position end
end
local DIR = {[0] = "東", "南東", "南", "南西", "西", "北西", "北", "北東"}
local out = {}
local only = NEAR
for _, c in pairs(list) do
  if not only or (c.x - only[1]) ^ 2 + (c.y - only[2]) ^ 2 <= only[3] ^ 2 then
  local worst
  for d = 0, 7 do
    local ux, uy = math.cos(d * math.pi / 4), math.sin(d * math.pi / 4)
    local open = true
    for _, o in pairs(list) do
      local ahead = (o.x - c.x) * ux + (o.y - c.y) * uy
      if o ~= c and ahead > 8 and ahead < 200 and math.abs((o.x - c.x) * uy - (o.y - c.y) * ux) < 20 then open = false break end
    end
    local n, near = 0, nil
    if open then
      for _, p in pairs(nests) do
        local x, y = p.x - c.x, p.y - c.y
        local dist = math.sqrt(x * x + y * y)
        if dist < 500 and x * ux + y * uy > dist * 0.92 then n = n + 1 near = math.min(near or dist, dist) end
      end
    end
    if n > 0 then
      local hx, hy = c.x + ux * 15, c.y + uy * 15
      local g = {gun = 0, laser = 0, dead = 0, dir = DIR[d], nests = n, near = near}
      for _, t in pairs(turrets) do
        if (t.x - hx) ^ 2 + (t.y - hy) ^ 2 < 625 then
          if t.ok then g[t.kind] = g[t.kind] + 1 else g.dead = g.dead + 1 end
        end
      end
      g.force = g.gun + g.laser * 2
      if not worst or g.force < worst.force then worst = g end
    end
  end
  if worst then worst.c = c out[#out + 1] = worst end
  end
end
table.sort(out, function(a, b) if a.force ~= b.force then return a.force < b.force end return a.c.n > b.c.n end)
rcon.print("設備の外れのうち、巣のある側を守るタレットが少ない所から（25 マス以内の数。地図に出ている巣だけ。群れがここへ来るとは限らない）")
for i = 1, math.min(MAX, #out) do
  local g, c = out[i], out[i].c
  local top, tn = nil, 0
  for n, k in pairs(c.names) do if k > tn then top, tn = n, k end end
  rcon.print(string.format("(%.0f, %.0f) %s など %d 台の%s側: レーザー %d・ガンタレット %d%s。巣 %d、一番近いのは %.0f マス",
    c.x, c.y, top, c.n, g.dir, g.laser, g.gun, g.dead > 0 and "（ほかに弾か電気のない物 " .. g.dead .. "）" or "", g.nests, g.near))
end
