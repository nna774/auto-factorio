local P = helpers.json_to_table(ARGS)
local s = game.surfaces[1]
local f = game.forces.player
local t = game.surfaces.railplan
if not t then
  t = game.create_surface("railplan", {width = 64, height = 64})
  t.generate_with_lab_tiles = true
  t.request_to_generate_chunks({0, 0}, 1)
  t.force_generate_chunk_requests()
end
local DN = {}
for k, v in pairs(defines.direction) do DN[v] = k end
local COST = {["straight-rail"] = 1, ["half-diagonal-rail"] = 2, ["curved-rail-a"] = 3, ["curved-rail-b"] = 3}
local variants = {}
local by_end = {}
local seen = {}
for _, n in pairs({"straight-rail", "half-diagonal-rail", "curved-rail-a", "curved-rail-b"}) do
  for d = 0, 15 do
    local e = t.create_entity{name = n, position = {0, 0}, direction = d, force = f}
    if e then
      local key = n .. ":" .. e.direction
      if not seen[key] then
        seen[key] = true
        local ends = {}
        for _, rd in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
          local l = e.get_rail_end(rd).location
          ends[#ends + 1] = {x = l.position.x - e.position.x, y = l.position.y - e.position.y, d = l.direction}
        end
        local box = {1e9, 1e9, -1e9, -1e9}
        for _, bb in pairs({e.bounding_box, e.secondary_bounding_box}) do
          if bb then
            local cx, cy = (bb.left_top.x + bb.right_bottom.x) / 2, (bb.left_top.y + bb.right_bottom.y) / 2
            local hx, hy = (bb.right_bottom.x - bb.left_top.x) / 2, (bb.right_bottom.y - bb.left_top.y) / 2
            local a = (bb.orientation or 0) * 2 * math.pi
            local ax = math.abs(hx * math.cos(a)) + math.abs(hy * math.sin(a))
            local ay = math.abs(hx * math.sin(a)) + math.abs(hy * math.cos(a))
            box = {math.min(box[1], cx - ax), math.min(box[2], cy - ay), math.max(box[3], cx + ax), math.max(box[4], cy + ay)}
          end
        end
        local v = {name = n, dir = e.direction, px = e.position.x % 2, py = e.position.y % 2, ends = ends,
          bb = {box[1] - e.position.x, box[2] - e.position.y, box[3] - e.position.x, box[4] - e.position.y}}
        variants[#variants + 1] = v
        for i = 1, 2 do
          local od = (ends[i].d + 8) % 16
          by_end[od] = by_end[od] or {}
          table.insert(by_end[od], {v = v, i = i})
        end
      end
      e.destroy()
    end
  end
end

local function snap(x, y, d)
  if d % 8 == 0 then return math.floor(x / 2) * 2 + 1, math.floor(y / 2 + 0.5) * 2 end
  if d % 8 == 4 then return math.floor(x / 2 + 0.5) * 2, math.floor(y / 2) * 2 + 1 end
  return math.floor(x / 2) * 2 + 1, math.floor(y / 2) * 2 + 1
end

local start
if P.from_rail then
  local r = s.find_entities_filtered{position = P.from, radius = 4, type = {"straight-rail", "half-diagonal-rail", "curved-rail-a", "curved-rail-b"}, force = f}
  local best, bd
  for _, e in pairs(r) do
    for _, rd in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
      local re = e.get_rail_end(rd)
      local probe = e.get_rail_end(rd)
      if not probe.move_natural() then
        local l = re.location
        local dd = (l.position.x - P.from[1]) ^ 2 + (l.position.y - P.from[2]) ^ 2
        if not bd or dd < bd then best, bd = l, dd end
      end
    end
  end
  if not best then rcon.print(helpers.table_to_json({error = "no free rail end near the start"})) return end
  start = {x = best.position.x, y = best.position.y, d = best.direction}
else
  local x, y = snap(P.from[1], P.from[2], P.from_dir)
  start = {x = x, y = y, d = P.from_dir}
end
local gx, gy = P.to[1], P.to[2]
local gd = P.to_dir

local function key(x, y, d) return x .. "," .. y .. "," .. d end
local minx = math.min(start.x, gx) - P.margin
local maxx = math.max(start.x, gx) + P.margin
local miny = math.min(start.y, gy) - P.margin
local maxy = math.max(start.y, gy) + P.margin

local soft = {tree = true, ["simple-entity"] = true, ["item-entity"] = true, ["corpse"] = true, ["fish"] = true}
local railish = {["straight-rail"] = true, ["half-diagonal-rail"] = true, ["curved-rail-a"] = true, ["curved-rail-b"] = true}
local check_cache = {}
local function piece_cost(v, px, py)
  local ck = v.name .. v.dir .. ":" .. px .. "," .. py
  local c = check_cache[ck]
  if c ~= nil then return c end
  local base = COST[v.name]
  if s.can_place_entity{name = v.name, position = {px, py}, direction = v.dir, force = f, build_check_type = defines.build_check_type.manual} then
    c = {cost = base}
  else
    local area = {{px + v.bb[1], py + v.bb[2]}, {px + v.bb[3], py + v.bb[4]}}
    local trees, hard = 0, false
    for _, e in pairs(s.find_entities_filtered{area = area}) do
      if soft[e.type] then
        if e.type ~= "item-entity" and e.type ~= "corpse" then trees = trees + 1 end
      elseif e.type ~= "character" and not railish[e.type] then
        hard = true
        break
      end
    end
    local water = 0
    if not hard then
      water = s.count_tiles_filtered{area = area, collision_mask = "water_tile"}
      if water > 0 and not P.landfill then hard = true end
    end
    if hard then c = false else c = {cost = base + trees * P.tree_cost + water * P.water_cost, trees = trees, water = water} end
  end
  check_cache[ck] = c
  return c
end

local heap = {}
local function push(n)
  heap[#heap + 1] = n
  local i = #heap
  while i > 1 do
    local p = math.floor(i / 2)
    if heap[p].f <= heap[i].f then break end
    heap[p], heap[i] = heap[i], heap[p]
    i = p
  end
end
local function pop()
  local top = heap[1]
  local last = table.remove(heap)
  if #heap > 0 then
    heap[1] = last
    local i = 1
    while true do
      local l, r, m = i * 2, i * 2 + 1, i
      if l <= #heap and heap[l].f < heap[m].f then m = l end
      if r <= #heap and heap[r].f < heap[m].f then m = r end
      if m == i then break end
      heap[m], heap[i] = heap[i], heap[m]
      i = m
    end
  end
  return top
end
local function h(x, y) return math.sqrt((x - gx) ^ 2 + (y - gy) ^ 2) * 0.5 * P.weight end

local g = {[key(start.x, start.y, start.d)] = 0}
local from = {}
push({x = start.x, y = start.y, d = start.d, f = h(start.x, start.y)})
local found
local n = 0
local best_d, best_u
while #heap > 0 and n < P.max_nodes do
  local u = pop()
  local uk = key(u.x, u.y, u.d)
  local gu = g[uk]
  if u.f <= gu + h(u.x, u.y) + 1e-6 then
    n = n + 1
    local hd = (u.x - gx) ^ 2 + (u.y - gy) ^ 2
    if not best_d or hd < best_d then best_d, best_u = hd, {x = u.x, y = u.y, d = u.d} end
    if math.abs(u.x - gx) <= 1.5 and math.abs(u.y - gy) <= 1.5 and (gd == nil or u.d == gd) then found = uk break end
    for _, c in pairs(by_end[u.d] or {}) do
      local v, i = c.v, c.i
      local px, py = u.x - v.ends[i].x, u.y - v.ends[i].y
      if px % 2 == v.px and py % 2 == v.py then
        local o = v.ends[3 - i]
        local nx, ny, nd = px + o.x, py + o.y, o.d
        if nx >= minx and nx <= maxx and ny >= miny and ny <= maxy then
          local pc = piece_cost(v, px, py)
          if pc then
            local nk = key(nx, ny, nd)
            local ng = gu + pc.cost
            if not g[nk] or ng < g[nk] then
              g[nk] = ng
              from[nk] = {prev = uk, name = v.name, dir = v.dir, x = px, y = py, trees = pc.trees, water = pc.water}
              push({x = nx, y = ny, d = nd, f = ng + h(nx, ny)})
            end
          end
        end
      end
    end
  end
end
if not found then
  rcon.print(helpers.table_to_json({error = "no route", nodes = n, start = start, closest = best_u}))
  return
end
local pieces = {}
local k = found
while from[k] do
  local st = from[k]
  table.insert(pieces, 1, {name = st.name, position = {st.x, st.y}, direction = DN[st.dir], trees = st.trees, water = st.water})
  k = st.prev
end
local tseen, wseen = {}, {}
local ntrees, nwater = 0, 0
for _, p in ipairs(pieces) do
  p.mine, p.fill = {}, {}
  if (p.trees or 0) > 0 or (p.water or 0) > 0 then
    local v
    for _, vv in pairs(variants) do if vv.name == p.name and DN[vv.dir] == p.direction then v = vv end end
    local area = {{p.position[1] + v.bb[1] - 0.5, p.position[2] + v.bb[2] - 0.5}, {p.position[1] + v.bb[3] + 0.5, p.position[2] + v.bb[4] + 0.5}}
    for _, e in pairs(s.find_entities_filtered{area = area, type = {"tree", "simple-entity"}}) do
      local ek = e.position.x .. "," .. e.position.y
      if not tseen[ek] then tseen[ek] = true ntrees = ntrees + 1 p.mine[#p.mine + 1] = {name = e.name, position = {e.position.x, e.position.y}} end
    end
    local ox, oy = 20 + (p.position[1] % 2), 20 + (p.position[2] % 2)
    for _, tl in pairs(s.find_tiles_filtered{area = area, collision_mask = "water_tile"}) do
      local wk = tl.position.x .. "," .. tl.position.y
      if not wseen[wk] then
        local rx, ry = tl.position.x - p.position[1] + ox, tl.position.y - p.position[2] + oy
        t.set_tiles({{name = "water", position = {rx, ry}}}, false)
        local blocks = not t.can_place_entity{name = p.name, position = {ox, oy}, direction = defines.direction[p.direction], force = f, build_check_type = defines.build_check_type.manual}
        t.set_tiles({{name = "lab-dark-1", position = {rx, ry}}}, false)
        if blocks then wseen[wk] = true nwater = nwater + 1 p.fill[#p.fill + 1] = {tl.position.x, tl.position.y} end
      end
    end
  end
  p.trees, p.water = nil, nil
end
rcon.print(helpers.table_to_json({start = start, nodes = n, pieces = pieces, ntrees = ntrees, nwater = nwater}))
