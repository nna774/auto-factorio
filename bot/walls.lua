local s = game.surfaces[1]
local f = game.forces.player
local only = NEAR
local LINK, PAD, R = 24, 24, 4
local KINDS = {"mining-drill", "furnace", "assembling-machine", "lab", "roboport", "boiler", "generator", "reactor", "rocket-silo", "solar-panel", "accumulator", "beacon", "storage-tank", "container", "logistic-container", "cargo-landing-pad"}
local cells = {}
for _, e in pairs(s.find_entities_filtered{force = f, type = KINDS}) do
  local cx, cy = math.floor(e.position.x / LINK), math.floor(e.position.y / LINK)
  local k = cx .. "," .. cy
  cells[k] = cells[k] or {cx = cx, cy = cy, list = {}}
  table.insert(cells[k].list, e)
end
local sites = {}
for _, c in pairs(cells) do
  if not c.seen then
    c.seen = true
    local todo, site = {c}, {}
    while #todo > 0 do
      local a = table.remove(todo)
      for _, e in pairs(a.list) do site[#site + 1] = e end
      for dx = -1, 1 do for dy = -1, 1 do
        local b = cells[(a.cx + dx) .. "," .. (a.cy + dy)]
        if b and not b.seen then b.seen = true todo[#todo + 1] = b end
      end end
    end
    if #site >= 3 then sites[#sites + 1] = site end
  end
end
table.sort(sites, function(a, b) return #a > #b end)

local function look(site)
  local x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
  for _, e in pairs(site) do
    x0, y0, x1, y1 = math.min(x0, e.position.x), math.min(y0, e.position.y), math.max(x1, e.position.x), math.max(y1, e.position.y)
  end
  x0, y0, x1, y1 = math.floor(x0) - PAD, math.floor(y0) - PAD, math.ceil(x1) + PAD, math.ceil(y1) + PAD
  local w, h = x1 - x0, y1 - y0
  local box = {{x0, y0}, {x1, y1}}
  local shut, wide, walls = {}, {}, 0
  local function stop(px, py, r)
    local x, y = math.floor(px - x0), math.floor(py - y0)
    for dy = -R, R do for dx = -R, R do
      local i, j = x + dx, y + dy
      if i >= 0 and j >= 0 and i < w and j < h then
        wide[j * w + i] = true
        if dx >= -r and dx <= r and dy >= -r and dy <= r then shut[j * w + i] = true end
      end
    end end
  end
  for _, e in pairs(s.find_entities_filtered{type = {"wall", "gate"}, force = f, area = box}) do
    walls = walls + 1
    stop(e.position.x, e.position.y, 0)
  end
  local tried = {}
  for _, e in pairs(s.find_entities_filtered{type = "cliff", area = {{x0 - 4, y0 - 4}, {x1 + 4, y1 + 4}}}) do
    local cx, cy = math.floor(e.position.x), math.floor(e.position.y)
    for y = math.max(y0, cy - 4), math.min(y1 - 1, cy + 4) do for x = math.max(x0, cx - 4), math.min(x1 - 1, cx + 4) do
      local k = (y - y0) * w + x - x0
      if not tried[k] then
        tried[k] = true
        if s.count_entities_filtered{type = "cliff", area = {{x, y}, {x + 1, y + 1}}, limit = 1} > 0 then stop(x + 0.5, y + 0.5, 0) end
      end
    end end
  end
  for _, t in pairs(s.find_tiles_filtered{collision_mask = "water_tile", area = box}) do stop(t.position.x, t.position.y, 0) end
  local filled = {}
  for k in pairs(shut) do filled[k] = true end
  for _, e in pairs(s.find_entities_filtered{force = f, type = {"pipe", "pipe-to-ground", "inserter", "ammo-turret", "electric-turret", "fluid-turret"}, area = box}) do
    local b = e.bounding_box
    for y = math.floor(b.left_top.y), math.ceil(b.right_bottom.y) - 1 do for x = math.floor(b.left_top.x), math.ceil(b.right_bottom.x) - 1 do
      if x >= x0 and y >= y0 and x < x1 and y < y1 then filled[(y - y0) * w + x - x0] = true end
    end end
  end
  local function flood(block, from)
    local far, list, i = {}, {}, 1
    for _, k in pairs(from) do if not block[k] then far[k] = -1 list[#list + 1] = k end end
    while list[i] do
      local k = list[i]
      i = i + 1
      local x = k % w
      local near = {x > 0 and k - 1 or -1, x < w - 1 and k + 1 or -1, k - w, k + w}
      for n = 1, 4 do
        local j = near[n]
        if j >= 0 and j < w * h and not far[j] and not block[j] then far[j] = k list[#list + 1] = j end
      end
    end
    return far, list
  end
  local rim = {}
  for x = 0, w - 1 do rim[#rim + 1] = x rim[#rim + 1] = (h - 1) * w + x end
  for y = 0, h - 1 do rim[#rim + 1] = y * w rim[#rim + 1] = y * w + w - 1 end
  local _, open = flood(wide, rim)
  local outer, edge = {}, open
  for _, k in pairs(open) do outer[k] = true end
  for _ = 1, R do
    local nxt = {}
    for _, k in pairs(edge) do
      local x = k % w
      for _, j in pairs{x > 0 and k - 1 or -1, x < w - 1 and k + 1 or -1, k - w, k + w} do
        if j >= 0 and j < w * h and not outer[j] and not shut[j] then outer[j] = true nxt[#nxt + 1] = j end
      end
    end
    edge = nxt
  end
  local bare, held = {}, {}
  for _, e in pairs(site) do
    local k = math.floor(e.position.y - y0) * w + math.floor(e.position.x - x0)
    if outer[k] then bare[#bare + 1] = e else held[#held + 1] = {e, k} end
  end
  local gaps = {}
  for _ = 1, #held > #bare and 12 or 0 do
    local far = flood(filled, rim)
    local hit
    for _, p in pairs(held) do if far[p[2]] then hit = p break end end
    if not hit then break end
    local k, after, best = hit[2], 0, nil
    while k ~= -1 and after < 3 * R do
      if outer[k] then after = after + 1 end
      local x, y = k % w, math.floor(k / w)
      for _, d in pairs{{1, 0}, {0, 1}} do
        local a, b = 0, 0
        while a < 12 and filled[(y - d[2] * a) * w + x - d[1] * a] == nil do a = a + 1 end
        while b < 12 and filled[(y + d[2] * b) * w + x + d[1] * b] == nil do b = b + 1 end
        local size = a + b - 1
        if a < 12 and b < 12 and (not best or size < best.size) then
          best = {size = size, x = x - d[1] * (a - 1), y = y - d[2] * (a - 1), dx = d[1], dy = d[2]}
        end
      end
      k = far[k]
    end
    if not best then break end
    local gx, gy = best.x + best.dx * math.floor(best.size / 2), best.y + best.dy * math.floor(best.size / 2)
    local ax, ay = x0 + best.x, y0 + best.y
    local what = {}
    for _, e in pairs(s.find_entities_filtered{force = f, area = {{ax + 0.1, ay + 0.1}, {ax + 0.9 + best.dx * (best.size - 1), ay + 0.9 + best.dy * (best.size - 1)}}}) do
      if e.type ~= "logistic-robot" and e.type ~= "construction-robot" and e.type ~= "character" then what[e.name] = true end
    end
    local names = {}
    for n in pairs(what) do names[#names + 1] = n end
    gaps[#gaps + 1] = string.format("(%g, %g) 幅 %d マス・%s", x0 + gx + 0.5, y0 + gy + 0.5, best.size, #names > 0 and table.concat(names, " と ") .. " の通り道" or "何もない")
    for dy = -R, R do for dx = -R, R do
      local i, j = gx + dx, gy + dy
      if i >= 0 and j >= 0 and i < w and j < h then filled[j * w + i] = true end
    end end
  end
  return walls, bare, held, gaps, {x0 + PAD, y0 + PAD, x1 - PAD, y1 - PAD}
end

if JSON then
  local res = {}
  for _, site in pairs(sites) do
    local _, bare = look(site)
    for _, e in pairs(bare) do res[#res + 1] = {e.name, e.position.x, e.position.y} end
  end
  rcon.print(helpers.table_to_json(res))
  return
end
for _, site in pairs(sites) do
  local cx, cy = 0, 0
  for _, e in pairs(site) do cx, cy = cx + e.position.x / #site, cy + e.position.y / #site end
  local near = not only
  if only then
    for _, e in pairs(site) do
      if (e.position.x - only[1]) ^ 2 + (e.position.y - only[2]) ^ 2 <= only[3] ^ 2 then near = true break end
    end
  end
  if near then
    local walls, bare, held, gaps, b = look(site)
    local head = string.format("(%.0f, %.0f) の拠点（設備 %d、x=%d〜%d・y=%d〜%d）", cx, cy, #site, b[1], b[3], b[2], b[4])
    if #gaps > 0 then
      rcon.print("壁が切れている: " .. head .. " のここから入れる: " .. table.concat(gaps, "、"))
    end
    if #bare > 0 then
      local n, names, eg = {}, {}, bare[1].position
      for _, e in pairs(bare) do n[e.name] = (n[e.name] or 0) + 1 end
      for k, v in pairs(n) do names[#names + 1] = {v, k} end
      table.sort(names, function(a, z) return a[1] > z[1] end)
      for i, v in ipairs(names) do names[i] = v[2] .. " " .. v[1] end
      rcon.print((#held > 0 and "壁の外にある: " or "壁で囲まれていない: ") .. head .. " の " .. #bare .. " 台: " .. table.concat(names, "・", 1, math.min(4, #names)) .. string.format("（例 (%g, %g)）", eg.x, eg.y))
    end
    if #gaps == 0 and #bare == 0 and ALL then rcon.print("囲めている: " .. head) end
  end
end
