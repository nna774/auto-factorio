-- Claude が操作するキャラクター。プレイヤー接続なしで動かすため、
-- RCON から remote.call("claude", ...) で行動を積み、on_tick で消化する。
-- 行動は人間と同じ制約（移動・到達距離・所持品・クラフト時間）を守る。

local bot = {}

local DIRS = {
  defines.direction.east, defines.direction.southeast, defines.direction.south, defines.direction.southwest,
  defines.direction.west, defines.direction.northwest, defines.direction.north, defines.direction.northeast,
}

local function log_line(msg)
  storage.log = storage.log or {}
  table.insert(storage.log, { tick = game.tick, msg = msg })
  if #storage.log > 200 then table.remove(storage.log, 1) end
end

local function char()
  local c = storage.char
  if c and c.valid then return c end
  return nil
end

-- 最初の 1 回だけ初期の持ち物を配る。死んだ後の作り直しでは配らない（持ち物は死体に残る）。
local function spawn_char(kit)
  local s = storage.home and game.surfaces[storage.home] or game.surfaces[1]
  local pos = s.find_non_colliding_position("character", { 0, 0 }, 20, 0.5) or { 0, 0 }
  local c = s.create_entity { name = "character", position = pos, force = "player" }
  if kit then
    for name, count in pairs({ ["iron-plate"] = 8, ["wood"] = 1, ["pistol"] = 1, ["firearm-magazine"] = 10,
      ["burner-mining-drill"] = 1, ["stone-furnace"] = 1 }) do
      c.insert { name = name, count = count }
    end
  end
  storage.char = c
  for _, p in pairs(game.connected_players) do
    if p.controller_type == defines.controllers.spectator then p.centered_on = c end
  end
  return c
end

local function dist(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return math.sqrt(dx * dx + dy * dy)
end

local function pos_of(t)
  return { x = t.x or t[1], y = t.y or t[2] }
end

local function inventory_table(c)
  return c.get_main_inventory().get_contents()
end

-- プレイヤー不在のキャラクターの手作業はゲームの「クラフトした」「建てた」条件に数えられないので、
-- 同じ条件をここで数えて技術を解禁する。
local function research_trigger(kind, name, count)
  storage.trigger_counts = storage.trigger_counts or {}
  local key = kind .. ":" .. name
  storage.trigger_counts[key] = (storage.trigger_counts[key] or 0) + count
  local force = game.forces.player
  for tname, tech in pairs(force.technologies) do
    local trig = tech.prototype.research_trigger
    if trig and trig.type == kind and not tech.researched then
      local target = trig.item or trig.entity
      if type(target) == "table" then target = target.name end
      local hit = target == name
      for _, one in pairs(trig.entities or {}) do hit = hit or one == name end
      if hit and storage.trigger_counts[key] >= (trig.count or 1) then
        local ready = true
        for _, pre in pairs(tech.prerequisites) do
          if not pre.researched then ready = false end
        end
        if ready then
          tech.researched = true
          log_line("research unlocked by trigger: " .. tname)
        end
      end
    end
  end
end

-- タスク --------------------------------------------------------------

local function finish(task, ok, msg)
  task.done = true
  task.ok = ok
  if msg then task.msg = msg end
  log_line((ok and "ok " or "FAIL ") .. task.type .. (msg and (": " .. msg) or ""))
end

-- つむぎが立ったままになる task。かかった tick を種類ごとに数える
local STANDING = { craft = true, request = true, build_wait = true, wait = true }

local function car_of(c)
  local v = c.vehicle
  return v and v.type == "car" and v or nil
end

local function stop_char(c)
  c.walking_state = { walking = false, direction = defines.direction.north }
  if car_of(c) then
    c.riding_state = { acceleration = defines.riding.acceleration.braking, direction = defines.riding.direction.straight }
    c.shooting_state = { state = defines.shooting.not_shooting }
  end
  c.mining_state = { mining = false }
end

-- 半径の中に候補が複数あれば、指定の位置に一番近いものを選ぶ（落ちている物を並べて拾う時に取り違えないため）
local RAIL_TYPES = { "straight-rail", "curved-rail-a", "curved-rail-b", "half-diagonal-rail" }
local BELTS = { "transport-belt", "underground-belt", "splitter" }
local BAND = 3

-- ゲームの道探しはベルトの流れを見ない。道から BAND マス以内で、流れに乗って早く着く道に引き直す。
-- 0.25 秒も縮まないなら nil を返す
local function ride_belts(c, path)
  if #path < 10 then return end
  local s, walk = c.surface, c.character_running_speed
  local function key(x, y) return x * 100000 + y end
  local tiles, on_path, xs, ys = {}, {}, {}, {}
  for i = 2, #path - 1 do
    local x, y = math.floor(path[i].position.x), math.floor(path[i].position.y)
    on_path[key(x, y)] = true
    xs[#xs + 1], ys[#ys + 1] = x, y
  end
  local any = false
  local function tile(x, y)
    local k = key(x, y)
    if tiles[k] ~= nil then return tiles[k] end
    local at = { x + 0.5, y + 0.5 }
    local t = false
    if on_path[k] or not s.entity_prototype_collides("character", at, false)
      and s.count_entities_filtered { type = RAIL_TYPES, position = at, radius = 1.5, limit = 1 } == 0 then
      t = { x = x, y = y, k = k, vx = 0, vy = 0 }
      local b = s.find_entities_filtered { type = BELTS, position = at, limit = 1 }[1]
      if b then
        any = true
        local v = b.prototype.belt_speed
        if b.direction == defines.direction.north then t.vy = -v elseif b.direction == defines.direction.south then t.vy = v
        elseif b.direction == defines.direction.east then t.vx = v else t.vx = -v end
      end
    end
    tiles[k] = t
    return t
  end
  local band = {}
  for i = 1, #xs do
    for dx = -BAND, BAND do for dy = -BAND, BAND do band[key(xs[i] + dx, ys[i] + dy)] = true end end
    tile(xs[i], ys[i])
  end
  if not any then
    for i = 1, #xs, 2 do
      for d = -BAND, BAND do tile(xs[i] + d, ys[i]) tile(xs[i], ys[i] + d) end
    end
    if not any then return end
  end
  local function cost(a, b)
    local dx, dy = b.x - a.x, b.y - a.y
    local len = (dx ~= 0 and dy ~= 0) and 1.41421 or 1
    local flow = ((a.vx + b.vx) * dx + (a.vy + b.vy) * dy) / 2 / len
    return len / (walk + flow) * (on_path[b.k] and 1 or 1.02)
  end
  local first, last = tile(xs[1], ys[1]), tile(xs[#xs], ys[#ys])
  local old = 0
  for i = 2, #xs do
    local a, b = tile(xs[i - 1], ys[i - 1]), tile(xs[i], ys[i])
    if a ~= b then
      if math.abs(a.x - b.x) > 1 or math.abs(a.y - b.y) > 1 then return end
      old = old + cost(a, b)
    end
  end
  local best, from, queued = { [first.k] = 0 }, {}, {}
  local todo, i, tail = { first }, 1, 1
  while i <= tail do
    local a = todo[i]
    todo[i], queued[a.k] = nil, nil
    i = i + 1
    for dx = -1, 1 do
      for dy = -1, 1 do
        local x, y = a.x + dx, a.y + dy
        if (dx ~= 0 or dy ~= 0) and band[key(x, y)] then
          local b = tile(x, y)
          -- 斜めは、両脇も空いている所だけ。角に引っかかる
          if b and (dx == 0 or dy == 0 or (on_path[a.k] and on_path[b.k]) or (tile(a.x, y) and tile(x, a.y))) then
            local n = best[a.k] + cost(a, b)
            if n < (best[b.k] or math.huge) - 1e-6 and n < old then
              best[b.k], from[b.k] = n, a
              if not queued[b.k] then
                queued[b.k] = true
                tail = tail + 1
                todo[tail] = b
              end
            end
          end
        end
      end
    end
  end
  if not best[last.k] or old - best[last.k] < 15 then return end
  local back, t = {}, last
  while t do
    back[#back + 1] = t
    t = from[t.k]
  end
  local new = { path[1] }
  for j = #back, 1, -1 do new[#new + 1] = { position = { x = back[j].x + 0.5, y = back[j].y + 0.5 } } end
  new[#new + 1] = path[#path]
  log_line(string.format("belts: %.1f s -> %.1f s", old / 60, best[last.k] / 60))
  return new
end

-- target へ向かう線の上で、target から keep マス以内の、歩ける升（水でない）の点を、なるべく遠くから探す
local function request_walk_path(c, task, goal, radius)
  task.path_id = c.surface.request_path {
    bounding_box = c.prototype.collision_box,
    collision_mask = c.prototype.collision_mask,
    start = c.position,
    goal = goal,
    force = c.force,
    radius = radius,
    entity_to_ignore = c,
    -- 既定では閉じた門を壁とみなす。キャラが近づけば門は開く
    can_open_gates = true,
    -- 既定の 1 マスの升目は、各マスの中心しか通れない。並んだアームや組立機の隙間はマスの境にあるので、1/8 マスで探す
    path_resolution_modifier = task.fine and 3 or 0,
    pathfind_flags = { cache = false, prefer_straight_paths = true },
  }
  storage.path_waiting = storage.path_waiting or {}
  storage.path_waiting[task.path_id] = task
end

-- 燃料の切れた機関車があるか。on_the_path のまま線路の途中に止まり、通り過ぎるのを待っても来ない（第 44 話）
local function out_of_fuel(t)
  for _, dir in pairs(t.locomotives) do
    for _, e in pairs(dir) do
      if e.get_fuel_inventory().is_empty() and e.burner.remaining_burning_fuel <= 0 then return true end
    end
  end
  return false
end

-- p から within マス以内に、走っている（走り出す）列車があるか。moving なら、いま動いている物だけを見る
local function train_near(surface, p, within, moving)
  for _, t in pairs(game.train_manager.get_trains { surface = surface }) do
    if math.abs(t.speed) > 0.01 or not moving and t.state == defines.train_state.on_the_path and not out_of_fuel(t) then
      for _, loco in pairs({ t.front_stock, t.back_stock }) do
        if loco and loco.valid and dist(loco.position, p) < within then return true end
      end
    end
  end
  return false
end

local function on_rail(surface, p)
  return #surface.find_entities_filtered { type = RAIL_TYPES, position = p, radius = 1.5, limit = 1 } > 0
end

-- 線路から離れて立てる、一番近い所。まっすぐ歩いて行ける所があれば、そちらを先にする
local function off_rail_point(s, from, force)
  local blocked
  local function free(p) return s.can_place_entity { name = "character", position = p, force = force } end
  for r = 2, 6 do
    for k = 0, 7 do
      local dx, dy = math.cos(k * math.pi / 4), math.sin(k * math.pi / 4)
      local p = { x = from.x + r * dx, y = from.y + r * dy }
      if #s.find_entities_filtered { type = RAIL_TYPES, position = p, radius = 2.5, limit = 1 } == 0 and free(p) then
        local clear = true
        for i = 1, r - 1 do clear = clear and free { x = from.x + i * dx, y = from.y + i * dy } end
        if clear then return p end
        blocked = blocked or p
      end
    end
  end
  return blocked
end

local function approach_point(c, target, keep)
  local td = dist(c.position, target)
  if td <= keep then return { c.position.x, c.position.y } end
  local s = c.surface
  local best
  local step = 0.5
  local r = keep
  while r >= 1 do
    local k = (td - r) / td
    local x, y = c.position.x + (target.x - c.position.x) * k, c.position.y + (target.y - c.position.y) * k
    if not s.get_tile(math.floor(x), math.floor(y)).collides_with("player") then best = { x, y } break end
    r = r - step
  end
  if not best then
    local k = (td - keep) / td
    best = { c.position.x + (target.x - c.position.x) * k, c.position.y + (target.y - c.position.y) * k }
  end
  return best
end

-- 発射台に重なっている手の届かない部品と、箱の上を飛ぶロボット
local NOT_TARGET = { character = true, ["item-request-proxy"] = true, ["logistic-robot"] = true, ["construction-robot"] = true, ["rocket-silo-rocket"] = true, ["rocket-silo-rocket-shadow"] = true, ["cargo-pod"] = true,
  corpse = true, ["rail-remnants"] = true, fire = true, stream = true, projectile = true, beam = true, sticker = true, explosion = true, ["smoke-with-trigger"] = true }

-- on = "つむぎ号" か on = "nauvis" の付いた作業は、つむぎがそこにいなくても、その画面を開いて行う。返す 2 つ目は、プラットフォームの時だけある
local function surface_of(c, task)
  if not task.on then return c.surface end
  local planet = game.planets[task.on]
  if planet and planet.surface then return planet.surface end
  for _, pf in pairs(c.force.platforms) do
    if pf.valid and pf.name == task.on and pf.surface then return pf.surface, pf end
  end
  error("no planet or space platform named " .. tostring(task.on))
end

-- 離れた星では建設ロボットしか手を出せない。ロボットの範囲の外なら、結果に付ける一言を返す
local function beyond_robots(c, task, p)
  local s, pf = surface_of(c, task)
  if not task.on or pf or #s.find_logistic_networks_by_construction_area(p, c.force) > 0 then return "" end
  return "; OUT OF ROBOT RANGE, nobody will come here"
end

local function find_target_entity(c, task)
  local s = surface_of(c, task)
  local p = pos_of(task.position)
  local best, bd
  for _, e in pairs(s.find_entities_filtered { position = p, radius = 0.8, name = task.name }) do
    if not NOT_TARGET[e.type] and (not task.item or e.type ~= "item-entity" or e.stack.name == task.item) then
      local d = dist(e.position, p)
      if not bd or d < bd then best, bd = e, d end
    end
  end
  return best
end

-- 手の届かない建物には、一度だけ自分で近づいてから続ける（place と同じ）。届けば true。
-- mine・take・insert が歩かず、採掘場の工事が途中で止まった（第 23 話）
local function reach_or_walk(c, task, e)
  if c.can_reach_entity(e) then return true end
  if task.approached then
    finish(task, false, "out of reach: " .. e.name)
    return false
  end
  task.approached = true
  -- 資源・木・岩は、手の届く距離が短い（約 2.7 マス）
  local short = e.type == "resource" or e.type == "tree" or e.type == "plant" or e.type == "simple-entity"
  local keep = short and math.max(0.5, c.resource_reach_distance - 1.2) or math.max(1, c.reach_distance - 2)
  local to = e.position
  if e.type == "simple-entity" then
    -- 遺跡のような大きな物は、中心を目指すと手前の縁で止まる
    local b = e.bounding_box
    to = { x = math.min(math.max(c.position.x, b.left_top.x), b.right_bottom.x), y = math.min(math.max(c.position.y, b.left_top.y), b.right_bottom.y) }
  end
  table.insert(storage.queue, 1, { type = "walk", position = approach_point(c, to, keep), radius = short and 0.4 or 1, unsafe = task.unsafe })
  return false
end

local handlers = {}

-- 酸や火の中心からこの距離までは踏んだとみなす。唾吐きとワームの酸は半径 1〜2
local ACID_NEAR = 2
local ACID_LOOK = 10

local function near_fire(fires, p)
  for _, q in pairs(fires) do
    if dist(q, p) < ACID_NEAR then return true end
  end
  return false
end

-- 道の先に酸があれば、その手前から先までを、よける道に差し替える。
-- 道探しは酸を避けないので、近くの 0.5 マスの升目を自分で探す。酸は通れない所にせず重くするだけなので、
-- 酸の中から歩き始める時や、ほかに道がない狭い所でも道が見つかる
local function around_acid(c, task)
  local s = c.surface
  local fires = {}
  for _, f in pairs(s.find_entities_filtered { type = "fire", position = c.position, radius = ACID_LOOK + 8 }) do
    fires[#fires + 1] = { x = f.position.x, y = f.position.y }
  end
  if #fires == 0 then return end
  local first, back
  local prev, run = c.position, 0
  for k = task.wp, #task.path do
    local q = task.path[k].position
    local d = dist(prev, q)
    local hot = false
    for i = 1, math.max(1, math.ceil(d * 2)) do
      local t = i / math.max(1, math.ceil(d * 2))
      if near_fire(fires, { x = prev.x + (q.x - prev.x) * t, y = prev.y + (q.y - prev.y) * t }) then hot = true end
    end
    run = run + d
    if hot then
      if not first and run > ACID_LOOK then return end
      first, back = first or k, nil
    elseif first and not back then
      back = k
    end
    if first and back and dist(task.path[back].position, q) >= 2 or run > ACID_LOOK + 8 then break end
    prev = q
  end
  if not first or not back then return end

  local sx, sy = c.position.x, c.position.y
  local goal = task.path[back].position
  local gx, gy = math.floor((goal.x - sx) * 2 + 0.5), math.floor((goal.y - sy) * 2 + 0.5)
  local lim = 2 * (ACID_LOOK + 8)
  local free = {}
  local function blocked(x, y)
    if x == 0 and y == 0 then return false end
    local k = x .. "," .. y
    if free[k] == nil then
      local px, py = sx + x / 2, sy + y / 2
      local area = { { px - 0.3, py - 0.3 }, { px + 0.3, py + 0.3 } }
      free[k] = s.count_tiles_filtered { area = area, collision_mask = "player", limit = 1 } == 0
      for _, e in pairs(free[k] and s.find_entities_filtered { area = area, collision_mask = "player" } or {}) do
        -- 門は近づけば開く
        if e ~= c and e.type ~= "gate" then free[k] = false break end
      end
    end
    return not free[k]
  end
  local function guess(x, y) return dist({ x = x, y = y }, { x = gx, y = gy }) end
  local open, seen = { { x = 0, y = 0, g = 0, f = guess(0, 0) } }, { ["0,0"] = 0 }
  local last
  for _ = 1, 3000 do
    local bi
    for i, n in ipairs(open) do if not bi or n.f < open[bi].f then bi = i end end
    if not bi then break end
    local n = table.remove(open, bi)
    if n.x == gx and n.y == gy then last = n break end
    if n.g <= seen[n.x .. "," .. n.y] then
      for dx = -1, 1 do
        for dy = -1, 1 do
          local x, y = n.x + dx, n.y + dy
          if (dx ~= 0 or dy ~= 0) and math.abs(x) <= lim and math.abs(y) <= lim and not blocked(x, y)
            and not (dx ~= 0 and dy ~= 0 and (blocked(n.x + dx, n.y) or blocked(n.x, n.y + dy))) then
            local g = n.g + ((dx ~= 0 and dy ~= 0) and 1.42 or 1) * (near_fire(fires, { x = sx + x / 2, y = sy + y / 2 }) and 8 or 1)
            local k = x .. "," .. y
            if not seen[k] or g < seen[k] then
              seen[k] = g
              open[#open + 1] = { x = x, y = y, g = g, f = g + guess(x, y), from = n }
            end
          end
        end
      end
    end
  end
  if not last then return end
  local way = {}
  while last.from do
    table.insert(way, 1, { position = { x = sx + last.x / 2, y = sy + last.y / 2 } })
    last = last.from
  end
  for k = back, #task.path do way[#way + 1] = task.path[k] end
  task.path, task.wp = way, 1
  task.around = (task.around or 0) + 1
end

local NEAR_ENOUGH = 5

-- まっすぐ行く線の上で道をふさぐ物と、通れるようにする手
local function in_the_way(c, from, to)
  local len, s, n, walls = dist(from, to), c.surface, { water = 0, lava = 0, cliff = 0, building = 0 }, nil
  for i = 1, math.floor(len) do
    local p = { x = from.x + (to.x - from.x) * i / len, y = from.y + (to.y - from.y) * i / len }
    local t = s.get_tile(p.x, p.y)
    if t.valid and t.collides_with("player") then
      local k = t.name:find("lava", 1, true) and "lava" or "water"
      n[k] = n[k] + 1
    end
    for _, e in pairs(s.find_entities_filtered { area = { { p.x - 0.4, p.y - 0.4 }, { p.x + 0.4, p.y + 0.4 } } }) do
      if e.type == "wall" then walls = walls or e.position
      elseif e.type == "cliff" then n.cliff = n.cliff + 1
      elseif e.type ~= "gate" and e.force == c.force and e.prototype.collision_mask.layers.player then n.building = n.building + 1 end
    end
  end
  local function can(recipe) return c.force.recipes[recipe] and c.force.recipes[recipe].enabled end
  local out = {}
  if walls then out[#out + 1] = string.format("wall at (%.0f, %.0f): a gate opens it", walls.x, walls.y) end
  if n.water > 0 then out[#out + 1] = string.format("water ~%d tiles: %s", n.water, can("landfill") and string.format("a 2-wide bridge takes ~%d landfill", n.water * 2) or "no landfill yet") end
  if n.lava > 0 then out[#out + 1] = string.format("lava ~%d tiles: %s", n.lava, can("foundation") and string.format("~%d foundation", n.lava * 2) or "cannot be filled yet, go around") end
  if n.cliff > 0 then out[#out + 1] = "cliff: " .. (can("cliff-explosives") and "cliff-explosives can clear it" or "cannot be blasted yet, go around") end
  if n.building > 0 then out[#out + 1] = "own buildings or pipes" end
  return #out > 0 and table.concat(out, "; ") or "nothing on the line itself; look at the farthest point"
end

-- 地図に出ている線だけを見る。まだ見ていない所の縄張りは、プレイヤーにも分からない
local function in_territory(c, p)
  local chunk = { math.floor(p.x / 32), math.floor(p.y / 32) }
  return c.force.is_chunk_charted(c.surface, chunk) and c.surface.get_territory_for_chunk(chunk) ~= nil
end

-- 見えている範囲で一番近い、縄張りの持ち主の頭
local function demolisher_near(c, radius)
  local best, best_d
  for _, e in pairs(c.surface.find_entities_filtered { type = "segmented-unit", position = c.position, radius = radius }) do
    local d = dist(c.position, e.position)
    if c.force.is_chunk_visible(c.surface, { math.floor(e.position.x / 32), math.floor(e.position.y / 32) }) and (not best_d or d < best_d) then
      best, best_d = e, d
    end
  end
  return best, best_d
end

-- walk: {type="walk", position={x,y}, radius?}
handlers.walk = function(c, task)
  if c.hub then return finish(task, false, "aboard a space platform; land first (use --on to build here)") end
  local car = car_of(c)
  if car then
    c.shooting_state = { state = defines.shooting.not_shooting }
    car.speed = 0
    c.driving = false
    if c.vehicle then return finish(task, false, "no room to get out of the " .. car.name .. "; drive to an open spot first") end
  end
  local goal = pos_of(task.position)
  local radius = task.radius or 1
  if dist(c.position, goal) <= radius then
    stop_char(c)
    local notes = {}
    -- 遠回りしても ok しか返らないと気づけないので、道のりが直線より大きく長い時は知らせる
    if task.path and task.start then
      local len, prev = 0, task.start
      local far, far_d = nil, 0
      local ax, ay = goal.x - task.start.x, goal.y - task.start.y
      local straight = math.sqrt(ax * ax + ay * ay)
      for _, w in ipairs(task.path) do
        len = len + dist(prev, w.position)
        prev = w.position
        if straight > 0 then
          local off = math.abs(ax * (w.position.y - task.start.y) - ay * (w.position.x - task.start.x)) / straight
          if off > far_d then far, far_d = w.position, off end
        end
      end
      if len > straight * 1.4 and len - straight > 20 then
        notes[#notes + 1] = string.format("detour: walked ~%.0f tiles for %.0f straight, farthest off the line at (%.0f, %.0f); on the straight line: %s", len, straight, far.x, far.y, in_the_way(c, task.start, goal))
      end
    end
    if task.train_wait then
      notes[#notes + 1] = string.format("waited %.0f s before the rails for a train to pass", task.train_wait / 60)
    end
    if task.short then notes[#notes + 1] = task.short end
    if task.around then notes[#notes + 1] = "went around acid or fire on the ground" end
    if task.territory then
      notes[#notes + 1] = string.format("crossed into a demolisher territory near (%.0f, %.0f): walking does not anger it, but building there does, and being near its body hurts", task.territory.x, task.territory.y)
    end
    local boss, boss_d = demolisher_near(c, 120)
    if boss then
      notes[#notes + 1] = string.format("demolisher head %.0f tiles away at (%.0f, %.0f), health %.0f", boss_d, boss.position.x, boss.position.y, boss.health)
    end
    if task.gear_warning then notes[#notes + 1] = task.gear_warning end
    -- ベルトの上で止まると、その後の wait の間に運ばれる（第 19 話）
    if c.surface.find_entities_filtered { position = c.position, type = { "transport-belt", "underground-belt", "splitter" }, limit = 1 }[1] then
      notes[#notes + 1] = "standing on a belt (it will carry you while you wait); walk 1 tile off it"
    end
    return finish(task, true, #notes > 0 and table.concat(notes, "; ") or nil)
  end
  if not task.path_requested then
    task.path_requested = true
    task.start = { x = c.position.x, y = c.position.y }
    -- 遠出の前に装備を整えていないと、着いた先で襲われて死ぬ（第 17 話）。止めはせず、結果に書く
    if dist(c.position, goal) > 100 then
      local lack = {}
      local armor = c.get_inventory(defines.inventory.character_armor)
      if armor and armor.is_empty() then lack[#lack + 1] = "armor" end
      local guns = c.get_inventory(defines.inventory.character_guns)
      if guns and guns.is_empty() then lack[#lack + 1] = "gun" end
      local ammo = c.get_inventory(defines.inventory.character_ammo)
      if ammo and ammo.is_empty() then lack[#lack + 1] = "ammo" end
      if #lack > 0 then
        task.gear_warning = "walked far without " .. table.concat(lack, "/") .. "; equip before leaving the base"
      end
    end
    -- 道探しは生成されていないチャンクを通れない。時間が止まっていると生成も進まないので、道筋のチャンクを先に作る
    local sx, sy = c.position.x, c.position.y
    local steps = math.ceil(dist(c.position, goal) / 32)
    local missing = false
    for i = 0, steps do
      local p = { x = sx + (goal.x - sx) * i / math.max(steps, 1), y = sy + (goal.y - sy) * i / math.max(steps, 1) }
      if not c.surface.is_chunk_generated { math.floor(p.x / 32), math.floor(p.y / 32) } then
        c.surface.request_to_generate_chunks(p, 1)
        missing = true
      end
    end
    if missing then c.surface.force_generate_chunk_requests() end
    request_walk_path(c, task, goal, radius)
    return
  end
  if task.path_failed and task.fallback then
    task.position, task.radius = task.fallback.position, task.fallback.radius
    task.fallback, task.path_failed, task.path_requested = nil, nil, nil
    return
  end
  if task.path_failed and not task.fine then
    task.fine, task.fine_from, task.path_failed = true, { x = c.position.x, y = c.position.y }, nil
    task.fine_count = (task.fine_count or 0) + 1
    request_walk_path(c, task, goal, radius)
    return
  end
  if task.path_failed then
    stop_char(c)
    -- 範囲を広げて道を探し直し、行ける一番近い所を返す（歩きはしない）
    task.near = (task.near or math.max(radius, 1)) * 2
    if task.near > 64 or task.near >= dist(c.position, goal) then
      return finish(task, false, "no path (found no reachable point near the goal)")
    end
    task.path_failed = nil
    request_walk_path(c, task, goal, task.near)
    return
  end
  if task.near and task.path then
    local e = task.path[#task.path].position
    -- すぐそばまで行けるなら、そこまで歩く。届かなければ、後の task が自分で近づく
    if dist(e, goal) <= NEAR_ENOUGH then
      task.short = string.format("the goal is blocked; stopped at (%.1f, %.1f), %.0f tiles short", e.x, e.y, dist(e, goal))
      task.position, task.radius, task.near = { x = e.x, y = e.y }, 1, nil
      return
    end
    return finish(task, false, string.format("no path; nearest reachable is about (%.1f, %.1f), %.0f tiles from the goal", e.x, e.y, dist(e, goal)))
  end
  if not task.path then return end
  if not task.wp and not task.unsafe then
    -- 道探しはワームの射程を避けないので、道筋が射程に入るなら歩かずに返す
    for i = 1, #task.path, 4 do
      local p = task.path[i].position
      local w = c.surface.find_entities_filtered { position = p, radius = 30, force = "enemy", type = "turret", limit = 1 }[1]
      if w then
        -- ワームが行き先への道の途中か、遠回りの途中かを判断できるよう、道のりと直線の長さも添える（第 18 話）
        local total, upto, prev = 0, 0, c.position
        for j, q in ipairs(task.path) do
          total = total + dist(prev, q.position)
          prev = q.position
          if j == i then upto = total end
        end
        task.path = nil
        stop_char(c)
        return finish(task, false, string.format("path passes %s at (%.0f, %.0f) (range ~25), %.0f tiles into a %.0f-tile path (straight %.0f); walk via a point 35+ tiles away from it, or add \"unsafe\":true", w.name, w.position.x, w.position.y, upto, total, dist(c.position, goal)))
      end
    end
  end
  if not task.wp and not in_territory(c, c.position) then
    for _, w in ipairs(task.path) do
      if in_territory(c, w.position) then
        task.territory = w.position
        break
      end
    end
  end
  task.wp = task.wp or 1
  local wp = task.path[task.wp]
  -- 細かい道は歩みが遅いので、隙間を抜けたら普通の道に引き直す。
  -- 2 度目も普通の道がないなら行き先の側が狭い。引き直すたびに道探しを待つので、細かい道のまま行く
  if task.fine and task.fine_count < 2 and dist(c.position, task.fine_from) > 12 and dist(c.position, goal) > 12 then
    task.fine, task.path_requested, task.path, task.wp, task.last_pos = nil, nil, nil, nil, nil
    stop_char(c)
    return
  end
  -- 狭い隙間は、入口の正面まで来てから曲がらないと角に当たる
  while wp and dist(c.position, wp.position) < (task.fine and 0.12 or 0.3) do
    task.wp = task.wp + 1
    wp = task.path[task.wp]
  end
  -- 線路に沿って歩いている時に列車が来たら、脇へよけて、通り過ぎてから道を探し直す（第 26 話）
  -- 待ちすぎた後は、動かない列車を待たない。動いている列車は、いつまでもよける（第 56 話）
  local tired = (task.train_wait or 0) >= 3600
  if game.tick % 5 == 0 and not task.dodge and on_rail(c.surface, c.position) and train_near(c.surface, c.position, 90, tired) then
    task.dodge = off_rail_point(c.surface, c.position, c.force)
  end
  if task.dodge then
    task.dodge_ticks = (task.dodge_ticks or 0) + 1
    local dx, dy = task.dodge.x - c.position.x, task.dodge.y - c.position.y
    if math.abs(dx) + math.abs(dy) > 0.5 and task.dodge_ticks < 120 then
      c.walking_state = { walking = true, direction = DIRS[math.floor(math.atan2(dy, dx) / (math.pi / 4) + 0.5) % 8 + 1] }
      return
    end
    stop_char(c)
    task.train_wait = (task.train_wait or 0) + 1
    if game.tick % 5 == 0 and not train_near(c.surface, c.position, 90, tired) then
      task.dodge, task.dodge_ticks, task.path, task.wp, task.last_pos = nil, nil, nil, nil, nil
      request_walk_path(c, task, goal, radius)
    end
    return
  end
  -- 線路の上を歩くと列車にひかれる（第 22 話、川の橋）。レールに乗る手前で、近くを列車が走っていれば通り過ぎるまで待つ。
  -- 橋のように、レールの上によける所がない時は、その長さの分（列車はキャラの約 8 倍速い）遠くの列車まで見る。
  -- よけられる線路でも同じだけ見ると、どこかの列車が動いている間ずっと待つ（第 56 話）
  if game.tick % 5 == 0 then
    local s = c.surface
    task.hold = nil
    if (task.train_wait or 0) < 3600 and not on_rail(s, c.position) then
      for k = task.wp, math.min(task.wp + 4, #task.path) do
        local q = task.path[k].position
        if dist(q, c.position) > 3 then break end
        if on_rail(s, q) then
          local run, prev = 0, q
          for j = k + 1, #task.path do
            local w = task.path[j].position
            if not on_rail(s, w) then break end
            if not off_rail_point(s, w, c.force) then run = run + dist(prev, w) end
            prev = w
            if run > 200 then break end
          end
          if train_near(s, q, 45 + run * 8) then task.hold = true end
          break
        end
      end
    end
  end
  if task.hold then
    c.walking_state = { walking = false, direction = defines.direction.north }
    task.train_wait = (task.train_wait or 0) + 1
    return
  end
  if wp and not task.sidestep and game.tick >= (task.acid_next or 0) then
    task.acid_next = game.tick + 10
    local before = task.around
    around_acid(c, task)
    if task.around ~= before then
      task.acid_next = game.tick + 45
      wp = task.path[task.wp]
    end
  end
  local target = wp and wp.position or goal
  local dx, dy = target.x - c.position.x, target.y - c.position.y
  local idx = math.floor(math.atan2(dy, dx) / (math.pi / 4) + 0.5) % 8 + 1
  task.ticks = (task.ticks or 0) + 1
  if task.sidestep then
    if task.ticks >= task.sidestep.till then
      task.sidestep, task.path_requested, task.path, task.wp = nil, nil, nil, nil
      stop_char(c)
      return
    end
    idx = (idx - 1 + task.sidestep.turn) % 8 + 1
  end
  c.walking_state = { walking = true, direction = DIRS[idx] }
  -- 引っかかり検知
  if task.ticks % 120 == 0 then
    if task.last_pos and dist(task.last_pos, c.position) < 0.5 then
      -- 8 方向にしか歩けず、道のそばの木の角に引っかかる。横へずれて道を引き直す
      task.stuck = (task.stuck or 0) + 1
      -- 門のすぐ外の木や、岩のすき間など、ずれる先がない所では切る・掘る
      local block
      if task.stuck == 3 then
        block = c.surface.find_entities_filtered { type = "tree", position = c.position, radius = 1.5, limit = 1 }[1]
        local bd
        for _, e in pairs(not block and c.surface.find_entities_filtered { type = "simple-entity", position = c.position, radius = 3.5 } or {}) do
          local d = dist(e.position, c.position)
          if e.prototype.count_as_rock_for_filtered_deconstruction and (not bd or d < bd) then block, bd = e, d end
        end
      end
      if block then
        stop_char(c)
        task.last_pos, task.path_requested, task.path, task.wp = nil, nil, nil, nil
        table.insert(storage.queue, 1, { type = "mine", position = { x = block.position.x, y = block.position.y }, name = block.name })
        return
      end
      local turn = ({ 1, -1, 2, -2, 3, -3 })[task.stuck]
      if turn then
        task.sidestep, task.last_pos = { till = task.ticks + 12, turn = turn }, nil
        return
      end
      stop_char(c)
      return finish(task, false, "stuck at " .. serpent.line(c.position))
    end
    if task.last_pos then task.stuck = nil end
    task.last_pos = c.position
  end
end

-- プレイヤーの付いていないキャラは資源を選択できず mining_state では掘れないので、手掘りの速さを真似て掘る。
local function mine_resource(c, task, e)
  local want = task.count or 1  -- 資源は尽きないので、数の指定がなければ 1 個で止める
  task.mined = task.mined or 0
  if task.mined >= want then
    c.mining_state = { mining = false }
    return finish(task, true, "mined " .. task.mined)
  end
  local mp = e.prototype.mineable_properties
  local speed = c.prototype.mining_speed * (1 + c.force.manual_mining_speed_modifier + c.character_mining_speed_modifier)
  task.progress = (task.progress or 0) + speed / mp.mining_time / 60
  if task.progress < 1 then return end
  task.progress = task.progress - 1
  for _, prod in pairs(mp.products or {}) do
    if prod.type == "item" then
      local n = prod.amount or prod.amount_min or 1
      if c.insert { name = prod.name, count = n } < n then
        c.mining_state = { mining = false }
        return finish(task, false, "inventory full after " .. task.mined)
      end
    end
  end
  task.mined = task.mined + 1
  research_trigger("mine-entity", e.name, 1)
  if e.amount > 1 or e.prototype.infinite_resource then
    e.amount = math.max(e.amount - 1, e.prototype.infinite_resource and 1 or 0)
  else
    e.deplete()
  end
end

-- mine: {type="mine", position={x,y}, name?, count?}  資源・木・岩・建物を手で掘る
-- 電柱を外したら電力網が分かれたままでないか、do の後に power_cuts.lua が見られるよう、となりの電柱を控える
local function note_power_cut(pole, split_ok)
  local near = {}
  local w = pole.get_wire_connector(defines.wire_connector_id.pole_copper, false)
  for _, con in pairs(w and w.connections or {}) do
    local o = con.target.owner
    if o.valid and o.type == "electric-pole" then near[#near + 1] = o end
  end
  storage.power_cuts = storage.power_cuts or {}
  -- 控えた電柱も続けて外す時は、その先の電柱に引き継ぐ
  for k = #storage.power_cuts, 1, -1 do
    local cut = storage.power_cuts[k]
    for i, o in pairs(cut.near) do
      if o == pole then
        if split_ok then
          table.remove(storage.power_cuts, k)
        else
          table.remove(cut.near, i)
          for _, n in pairs(near) do cut.near[#cut.near + 1] = n end
        end
        break
      end
    end
  end
  if #near > 1 and not split_ok then
    table.insert(storage.power_cuts, { position = pole.position, near = near })
  end
end

handlers.mine = function(c, task)
  local p = pos_of(task.position)
  -- 掘り終えた後、そばの別の物を続けて掘らないよう、始めた相手だけを見る
  local e
  if task.started and task.target then e = task.target.valid and task.target or nil else e = find_target_entity(c, task) end
  if not e then
    c.mining_state = { mining = false }
    if task.started then return finish(task, true, "target gone") end
    return finish(task, false, "nothing to mine at " .. serpent.line(p))
  end
  if not reach_or_walk(c, task, e) then
    c.mining_state = { mining = false }
    return
  end
  if not task.started then
    if e.type == "electric-pole" then note_power_cut(e, task.split_ok) end
    task.started = true
    if e.type ~= "resource" then task.target = e end
    task.before = c.get_item_count(task.item or (e.type == "resource" and e.name or nil) or "wood")
  end
  if e.type == "item-entity" then
    -- mining_state は位置の一番上の物を掘るので、建物の上に落ちた物だと建物を掘ってしまう
    local n = c.insert(e.stack)
    if n == 0 then return finish(task, false, "inventory full") end
    e.destroy()
    return finish(task, true, "picked up " .. n)
  end
  if e.type == "resource" then
    return mine_resource(c, task, e)
  end
  task.ticks = (task.ticks or 0) + 1
  -- 掘るのに 10 秒を越える大きな物もあるので、待つ長さは掘る時間から決める
  local speed = c.prototype.mining_speed * (1 + c.force.manual_mining_speed_modifier + c.character_mining_speed_modifier)
  local need = (e.prototype.mineable_properties.mining_time or 0) / speed * 60
  if task.ticks > need + 1200 or task.ticks > need + 600 and c.get_item_count(task.item or "wood") == task.before then
    c.mining_state = { mining = false }
    local full = c.get_main_inventory().count_empty_stacks() == 0
    return finish(task, false, "mining did not finish: " .. e.name .. (full and " (inventory full)" or ""))
  end
  -- 位置で選ぶと、重なった木や死骸が選ばれて掘れないことがある
  c.selected = e
  if c.selected ~= e then c.update_selected_entity(e.position) end
  c.mining_state = { mining = true, position = e.position }
end

-- repair: {type="repair", position={x,y}, name?}  手持ちの修理パックで設備を直す
-- gather: {type="gather", position, radius?, item?}  地面に落ちた物を、手の届く範囲でまとめて拾う
handlers.gather = function(c, task)
  local p = pos_of(task.position)
  local near, bd
  local lying = {}
  for _, e in pairs(c.surface.find_entities_filtered { type = "item-entity", position = p, radius = task.radius or 8 }) do
    if not task.item or e.stack.name == task.item then
      lying[#lying + 1] = e
      local d = dist(e.position, p)
      if not bd or d < bd then near, bd = e, d end
    end
  end
  if not near then return finish(task, false, "nothing on the ground near " .. serpent.line(p)) end
  if not reach_or_walk(c, task, near) then return end
  local got, left, at, full = {}, 0, nil, false
  for _, e in pairs(lying) do
    local name = e.stack.name
    local n = not full and c.can_reach_entity(e) and c.insert(e.stack) or 0
    if n > 0 then
      got[name] = (got[name] or 0) + n
      if n < e.stack.count then e.stack.count = e.stack.count - n left, full, at = left + 1, true, at or e.position else e.destroy() end
    else
      left, at = left + 1, at or e.position
      full = full or c.can_reach_entity(e)
    end
  end
  local o = {}
  for name, n in pairs(got) do o[#o + 1] = n .. " " .. name end
  finish(task, #o > 0, "picked up " .. (#o > 0 and table.concat(o, ", ") or "nothing")
    .. (left > 0 and string.format("; %d still on the ground, one at (%.0f, %.0f)", left, at.x, at.y) or "") .. (full and " (inventory full)" or ""))
end

-- 修理パックの speed は 1 tick に直す体力。耐久も同じだけ減る
local function mend(c, e)
  local pack = c.get_main_inventory().find_item_stack("repair-pack")
  if not pack then return false end
  local heal = math.min(pack.prototype.speed, e.max_health - e.health, pack.durability)
  e.health = e.health + heal
  pack.drain_durability(heal)
  return true
end

handlers.repair = function(c, task)
  local e = find_target_entity(c, task)
  if not e then return finish(task, false, "no entity at " .. serpent.line(task.position)) end
  if not reach_or_walk(c, task, e) then return end
  if not e.max_health or e.health >= e.max_health then return finish(task, true, "repaired to " .. math.floor(e.health or 0)) end
  if not mend(c, e) then return finish(task, false, "no repair-pack (" .. math.floor(e.health) .. "/" .. e.max_health .. ")") end
end

-- craft: {type="craft", recipe=..., count=n, wait?=true}
handlers.craft = function(c, task)
  task.recipe = task.recipe or task.item or task.name
  if not prototypes.recipe[task.recipe or ""] then return finish(task, false, "no such recipe: " .. tostring(task.recipe)) end
  if not task.started then
    task.started = true
    -- first: 列の先頭に割り込む。前の列を取り消して材料を戻し、これを積んでから積み直す
    local before = {}
    if task.first then
      -- 取り消すと中間品の項目も一緒に消えて列が縮むので、毎回いまの末尾を取る
      while c.crafting_queue_size > 0 do
        local it = c.crafting_queue[c.crafting_queue_size]
        if not it.prerequisite then table.insert(before, 1, { recipe = it.recipe, count = it.count }) end
        c.cancel_crafting { index = it.index, count = it.count }
      end
    end
    local n = c.begin_crafting { recipe = task.recipe, count = task.count or 1, silent = true }
    for _, it in ipairs(before) do c.begin_crafting { recipe = it.recipe, count = it.count, silent = true } end
    if n == 0 then return finish(task, false, "cannot craft " .. task.recipe) end
    task.queued = n
    if n < (task.count or 1) then
      local lack = {}
      for _, ing in pairs(prototypes.recipe[task.recipe].ingredients) do
        local want = ing.amount * ((task.count or 1) - n)
        if ing.type == "item" and c.get_item_count(ing.name) < want then lack[#lack + 1] = string.format("%s %d/%d", ing.name, c.get_item_count(ing.name), want) end
      end
      task.short = string.format("; only %d of %d, not enough materials for the rest (%s)", n, task.count, table.concat(lack, ", "))
    end
    task.goal = {}
    for _, prod in pairs(prototypes.recipe[task.recipe].products) do
      if prod.type == "item" then task.goal[prod.name] = c.get_item_count(prod.name) + (prod.amount or 1) * n end
    end
    if task.wait == false then
      -- 完成を待たない場合は、予約した時点で条件に数える
      for _, prod in pairs(prototypes.recipe[task.recipe].products) do
        if prod.type == "item" then research_trigger("craft-item", prod.name, (prod.amount or 1) * n) end
      end
      return finish(task, not task.short, "queued " .. n .. (task.short or ""))
    end
    return
  end
  -- 後ろに別のクラフトが並んでいても、これの品物がそろったら終わる
  local got = true
  for name, want in pairs(task.goal or {}) do
    if c.get_item_count(name) < want then got = false end
  end
  if c.crafting_queue_size == 0 or got then
    for _, prod in pairs(prototypes.recipe[task.recipe].products) do
      if prod.type == "item" then research_trigger("craft-item", prod.name, (prod.amount or 1) * task.queued) end
    end
    finish(task, not task.short, "crafted " .. task.queued .. "x " .. task.recipe .. (task.short or ""))
  end
end

local function damaged_near(c, radius)
  local out = {}
  for _, e in pairs(c.surface.find_entities_filtered { force = c.force, position = c.position, radius = radius }) do
    if e.type ~= "character" and e.max_health and e.max_health > 0 and e.health and e.health < e.max_health then
      out[#out + 1] = e
    end
  end
  return out
end

-- repair_all: {type="repair_all", radius=20} 近くの傷んだ建物を、近い順に歩いて回って直す
handlers.repair_all = function(c, task)
  if c.get_item_count("repair-pack") == 0 then return finish(task, false, "no repair-pack") end
  local left, skipped = {}, 0
  for _, e in pairs(damaged_near(c, task.radius or 20)) do
    if c.surface.count_entities_filtered { force = "enemy", type = { "unit", "turret", "unit-spawner" }, position = e.position, radius = 30, limit = 1 } > 0 then
      skipped = skipped + 1
    else
      left[#left + 1] = e
    end
  end
  if #left == 0 then return finish(task, true, "nothing to repair" .. (skipped > 0 and (" (" .. skipped .. " near enemies skipped)") or "")) end
  local here, steps = c.position, {}
  while #left > 0 do
    local bi, bd
    for i, e in ipairs(left) do
      local d = dist(e.position, here)
      if not bd or d < bd then bi, bd = i, d end
    end
    local e = table.remove(left, bi)
    local p = { x = e.position.x, y = e.position.y }
    steps[#steps + 1] = { type = "walk", position = p, radius = 5 }
    steps[#steps + 1] = { type = "repair", position = p, name = e.name }
    here = p
  end
  for i = #steps, 1, -1 do table.insert(storage.queue, 2, steps[i]) end
  finish(task, true, "repairing " .. (#steps / 2) .. " buildings" .. (skipped > 0 and (", " .. skipped .. " near enemies skipped") or ""))
end

-- cancel_craft: {type="cancel_craft", recipe?=...} 手作業クラフトの列を取り消し、材料を持ち物に戻す
handlers.cancel_craft = function(c, task)
  local n = 0
  -- count を付けると、その数だけ後ろから取り消す（第 19 話で、20 個のつもりが 97 個全部消えた）
  local left = task.count or math.huge
  for i = c.crafting_queue_size, 1, -1 do
    if left <= 0 then break end
    -- 取り消すと中間品の項目も消えて列が縮む。中間品の項目（prerequisite）を取り消すと、それを使う物まで消える
    local it = i <= c.crafting_queue_size and c.crafting_queue[i]
    if it and not it.prerequisite and (not task.recipe or it.recipe == task.recipe) then
      local k = math.min(it.count, left)
      n = n + k
      left = left - k
      c.cancel_crafting { index = it.index, count = k }
    end
  end
  finish(task, true, "cancelled " .. n)
end

-- place: {type="place", name=..., position={x,y}, direction?="north"}
-- set_recipe は中の材料を返すだけで、受け取らないと消える（第 77 話で大型の掘削機 1 台分を失った）。
-- 離れた所の機械や手持ちに入らない分は、地面に置いてロボットに拾わせる
local function change_recipe(c, e, recipe)
  local near = c.surface == e.surface and dist(c.position, e.position) < 20
  local out = {}
  for _, st in pairs(e.set_recipe(recipe) or {}) do
    local stack = { name = st.name, count = st.count, quality = st.quality }
    local got = near and c.insert(stack) or 0
    if got < st.count then
      stack.count = st.count - got
      e.surface.spill_item_stack { position = e.position, stack = stack, force = c.force, allow_belts = false }
    end
    out[#out + 1] = st.count .. " " .. st.name .. (got < st.count and " (on the ground, robots pick it up)" or "")
  end
  return #out > 0 and table.concat(out, ", ") or nil
end

-- 防具を品名と数だけで渡すと、枠に付けた装備が消える（第 56 話から外骨格などをなくしていた）。枠ごと移し、移した数を返す
local function move_fitted(from, to, name, count)
  local moved = 0
  for i = 1, #from do
    local st = from[i]
    if moved < count and st.valid_for_read and st.name == name and st.grid then
      local free = to.find_empty_stack(name)
      if not free or not free.transfer_stack(st) then break end
      moved = moved + 1
    end
  end
  return moved
end

-- equip: {type="equip", item=...} 持ち物の武器・弾・防具を、その欄に着ける。欄に別の物があれば持ち物へ戻す
handlers.equip = function(c, task)
  local name = task.item or task.name
  local proto = name and prototypes.item[name]
  if not proto then return finish(task, false, "unknown item " .. tostring(name)) end
  if proto.place_as_equipment_result then
    local armor = c.get_inventory(defines.inventory.character_armor)[1]
    local grid = armor.valid_for_read and armor.grid
    if not grid then return finish(task, false, "wear an armor with an equipment grid first") end
    local put, want = 0, math.min(task.count or 1000, c.get_item_count(name))
    if want == 0 then return finish(task, false, "no " .. name .. " in inventory") end
    while put < want and grid.put { name = proto.place_as_equipment_result.name } do
      c.remove_item { name = name, count = 1 }
      put = put + 1
    end
    return finish(task, put > 0, string.format("put %d %s into %s%s", put, name, armor.name, put < want and "; no room for the rest" or ""))
  end
  local slot = ({ ammo = "character_ammo", gun = "character_guns", armor = "character_armor" })[proto.type]
  if not slot then return finish(task, false, name .. " is not a gun, ammo or armor") end
  local main = c.get_main_inventory()
  local have = main.get_item_count(name)
  if have == 0 then return finish(task, false, "no " .. name .. " in inventory") end
  local inv = c.get_inventory(defines.inventory[slot])
  if proto.type == "armor" then
    local best
    for i = 1, #main do
      local st = main[i]
      if st.valid_for_read and st.name == name and (not best or st.grid and #st.grid.equipment > #best.grid.equipment) then best = st end
    end
    local old = inv[1].valid_for_read and inv[1].name
    if not inv[1].swap_stack(best) then return finish(task, false, "could not equip " .. name) end
    local fitted = inv[1].grid and #inv[1].grid.equipment or 0
    return finish(task, true, string.format("equipped %s (%d equipment in its grid)%s", name, fitted, old and "; took off " .. old or ""))
  end
  local back = {}
  for i = 1, #inv do
    local st = inv[i]
    if st.valid_for_read and st.name ~= name then
      local cnt, nm = st.count, st.name
      if main.insert(st) < cnt then return finish(task, false, "inventory full; cannot take off " .. nm) end
      st.clear()
      back[#back + 1] = cnt .. " " .. nm
    end
  end
  local n = inv.insert { name = name, count = have }
  if n > 0 then main.remove { name = name, count = n } end
  if n == 0 then return finish(task, false, "could not equip " .. name .. " (no matching gun?)") end
  finish(task, true, "equipped " .. n .. " " .. name .. (#back > 0 and ("; took off " .. table.concat(back, ", ")) or ""))
end

-- 品名と数だけで渡すと、傷ついた建物が新品に戻る。傷（health は 0〜1 の割合）を付けて枠ごとに移し、移した数を返す
local function hand_over(from, to, name, count, quality)
  local moved = 0
  for i = 1, #from do
    local st = from[i]
    if moved < count and st.valid_for_read and st.name == name and (not quality or st.quality.name == quality) then
      local want = math.min(st.count, count - moved)
      local n = to.insert { name = name, count = want, quality = st.quality.name, health = st.health }
      if n > 0 then st.count = st.count - n end
      moved = moved + n
      if n < want then break end
    end
  end
  return moved
end

-- 置いた物の分を手持ちから減らし、その品の傷を建物へ写す。傷の少ない物から使い、hurt なら多い物から使う
local function spend_on(c, e, item, need, hurt)
  local main, best = c.get_main_inventory(), nil
  for i = 1, #main do
    local st = main[i]
    if st.valid_for_read and st.name == item and st.count >= need
      and (not best or hurt and st.health < best.health or not hurt and st.health > best.health) then best = st end
  end
  if best then
    if e.valid and e.health then e.health = e.max_health * best.health end
    best.count = best.count - need
    return
  end
  c.remove_item { name = item, count = need }
end

-- place と ghost の name を、建物の名前・要る品・要る数にする
local function resolve_place(task)
  -- 品名と建物名が違う物がある（レールは品 rail を置くと straight-rail になる）。どちらで渡されても置けるようにする
  -- 置く物を item だけで書いても読む
  local name, item, need = task.name or task.item, task.name and task.item, 1
  if not prototypes.entity[name] and prototypes.item[name] and prototypes.item[name].place_result then
    item = item or name
    name = prototypes.item[name].place_result.name
  end
  if not prototypes.entity[name] then return nil end
  if not item then
    local its = prototypes.entity[name].items_to_place_this
    if its and its[1] then item, need = its[1].name, its[1].count or 1 else item = name end
  end
  return name, item, need
end

-- 同じ所にある、上から置き換えられる別の設備（石のかまど・遅いベルトなど）
local function replaceable_at(s, force, name, p, dir)
  local group = prototypes.entity[name].fast_replaceable_group
  if not group then return nil end
  local b = prototypes.entity[name].collision_box
  local wide = dir % 8 == 4
  local w, h = wide and b.right_bottom.y or b.right_bottom.x, wide and b.right_bottom.x or b.right_bottom.y
  local old
  for _, o in pairs(s.find_entities_filtered { area = { { p.x - w, p.y - h }, { p.x + w, p.y + h } }, force = force }) do
    if o.name ~= name and o.prototype.fast_replaceable_group == group then old = o end
  end
  return old
end

local function footprint(name, p, dir)
  local b = prototypes.entity[name].collision_box
  local wide = dir % 8 == 4
  local w, h = wide and b.right_bottom.y or b.right_bottom.x, wide and b.right_bottom.x or b.right_bottom.y
  return { { p.x - w, p.y - h }, { p.x + w, p.y + h } }
end

-- 置く所をふさぐ物を、切れる物（木と岩）・自分・ほかの物の名前に分ける
local function blockers(c, name, p, dir)
  local trees, me, others = {}, false, {}
  for _, e in pairs(c.surface.find_entities_filtered { area = footprint(name, p, dir) }) do
    if e == c then me = true
    elseif e.type == "tree" or (e.type == "simple-entity" and e.minable) then trees[#trees + 1] = e
    elseif e.type ~= "resource" and e.type ~= "corpse" and e.type ~= "item-entity" and e.type ~= "fire"
      and next(e.prototype.collision_mask.layers) then others[#others + 1] = e.name end
  end
  return trees, me, others
end

-- 置く所の外で、立てる一番近い点
local function clear_spot(c, name, p, dir, from)
  local a = footprint(name, p, dir)
  local best
  for _, q in ipairs { { from.x, a[1][2] - 0.8 }, { from.x, a[2][2] + 0.8 }, { a[1][1] - 0.8, from.y }, { a[2][1] + 0.8, from.y } } do
    local at = { x = q[1], y = q[2] }
    if c.surface.can_place_entity { name = "character", position = at, force = c.force } and (not best or dist(at, c.position) < dist(best, c.position)) then best = at end
  end
  return best
end

-- 回せる向きは建物ごとに違うので、ゲームの回転に任せる。目当ての向きにならなければ元へ戻す
local function turn_to(e, dir, underground)
  local function there() return e.direction == dir and (e.type ~= "underground-belt" or e.belt_to_ground_type == (underground or "input")) end
  local n = 0
  while n < 4 do
    if there() then return true end
    if not e.rotate() then break end
    n = n + 1
  end
  if there() then return true end
  for _ = 1, n do e.rotate { reverse = true } end
  return false
end

-- 溶岩の下は地下ベルトがつながらないが、入口も出口も断られずに置けてしまう（第 76 話）
local function cut_tunnel(e)
  if e.type ~= "underground-belt" or e.underground_belt_neighbour then return "" end
  local v = ({ [0] = { 0, -1 }, [4] = { 1, 0 }, [8] = { 0, 1 }, [12] = { -1, 0 } })[e.direction]
  local way = e.belt_to_ground_type == "input" and 1 or -1
  for k = 1, e.prototype.max_underground_distance do
    local x, y = e.position.x + v[1] * way * k, e.position.y + v[2] * way * k
    local o = e.surface.find_entities_filtered { name = e.name, position = { x, y }, radius = 0.1, force = e.force, limit = 1 }[1]
    if o and o.direction == e.direction and o.belt_to_ground_type ~= e.belt_to_ground_type then
      return string.format("; NOT connected to the other end at (%g, %g): something between them (lava?) blocks the tunnel", x, y)
    end
    if o then return "" end
  end
  return ""
end

local function in_the_making(c, item)
  for _, it in pairs(c.crafting_queue_size > 0 and c.crafting_queue or {}) do
    for _, prod in pairs(not it.prerequisite and prototypes.recipe[it.recipe].products or {}) do if prod.name == item then return true end end
  end
  return false
end

handlers.place = function(c, task)
  local p = pos_of(task.position)
  local name, item, need = resolve_place(task)
  if not name then return finish(task, false, "unknown entity " .. tostring(task.name)) end
  local dir = task.direction and defines.direction[task.direction] or defines.direction.north
  local s = c.surface
  -- 中断した工事の続きで、もう置いてある物は飛ばす。失敗にすると後の task が積まれない（第 27 話）
  local same = s.find_entities_filtered { name = name, position = p, radius = 0.1, force = c.force, limit = 1 }[1]
  -- 組立機は、向きを書いた時だけ向きを比べる。向きは液体を使うレシピの時にだけある
  if same and same.type == "assembling-machine" and not task.direction then dir = same.direction end
  if same and (same.direction ~= dir or (same.type == "underground-belt" and same.belt_to_ground_type ~= (task.underground or "input"))) then same = nil end
  local turn = s.find_entities_filtered { name = name, position = p, radius = 0.1, force = c.force, limit = 1 }[1]
  if not same and not turn and c.get_item_count(item) < need then
    if in_the_making(c, item) then return end
    return finish(task, false, "need " .. need .. " " .. item .. " in inventory")
  end
  if dist(c.position, p) > c.build_distance then
    -- walk の radius の分だけ遠くで止まり、届かないことがある（第 19 話）。一度だけ近づいてから置き直す
    if task.approached then return finish(task, false, "too far to place") end
    task.approached = true
    -- 置く所が水（埋め立てながら線路を延ばす時など）でも歩けるよう、置く所へ向かって置ける距離の手前の点まで歩く
    table.insert(storage.queue, 1, { type = "walk", position = approach_point(c, p, math.max(1, c.build_distance - 3)), radius = 1, unsafe = task.unsafe,
      fallback = { position = { p.x, p.y }, radius = math.max(1, c.build_distance - 2) } })
    return
  end
  if same then
    apply_settings(same, task)
    return finish(task, true, "already there: " .. name .. " at " .. serpent.line(p))
  end
  -- 同じ物が違う向きで置いてあれば、普通のプレイと同じく向きだけ変える
  if turn then
    apply_settings(turn, task)
    if turn_to(turn, dir, task.underground) then return finish(task, true, "turned " .. name .. " at " .. serpent.line(p)) end
    if turn.type == "assembling-machine" then return finish(task, false, "cannot turn " .. name .. ": only a recipe with fluid has a direction") end
    if c.get_item_count(item) < need then return finish(task, false, "cannot turn " .. name .. " in place; hold one and place it again, or mine it first") end
  end
  -- 地下ベルトの出口を置き換えられるかは、逆向きで聞かないと断られる
  local ask = task.underground == "output" and (dir + 8) % 16 or dir
  if not s.can_place_entity { name = name, position = p, direction = ask, force = c.force,
        build_check_type = defines.build_check_type.manual } then
    local trees, me, others = blockers(c, name, p, dir)
    if not task.cleared and #others == 0 and (me or #trees > 0) then
      task.cleared = true
      for _, t in ipairs(trees) do
        table.insert(storage.queue, 1, { type = "mine", name = t.name, position = { t.position.x, t.position.y } })
      end
      -- 木は手の届く距離が短いので、置く所のすぐ横から切る
      local out = clear_spot(c, name, p, dir, #trees > 0 and p or c.position)
      if out then table.insert(storage.queue, 1, { type = "walk", position = { out.x, out.y }, radius = 0.4, unsafe = task.unsafe }) end
      return
    end
    for _, t in ipairs(trees) do others[#others + 1] = t.name end
    if me then others[#others + 1] = "yourself" end
    return finish(task, false, "cannot place " .. name .. " at " .. serpent.line(p) .. (#others > 0 and ("; blocked by " .. table.concat(others, ", ")) or ""))
  end
  -- 同じ所の旧い設備（石のかまど・遅いベルトなど）は、普通のプレイと同じく置き換える。しないと重なって建つ（第 26 話）
  local old = replaceable_at(s, c.force, name, p, dir)
  old = old and old.name
  -- 地下ベルトは underground = "input"/"output" で入口・出口を決める
  local e = s.create_entity { name = name, position = p, direction = dir, force = c.force,
    raise_built = true, type = task.underground, fast_replace = old ~= nil, character = old and c or nil }
  if not e then return finish(task, false, "create failed") end
  apply_settings(e, task)
  spend_on(c, e, item, need, task.hurt)
  research_trigger("build-entity", name, 1)
  finish(task, true, "placed " .. name .. " at " .. serpent.line(e.position) .. (old and (" (replaced " .. old .. ")") or "") .. cut_tunnel(e))
end

-- fort: {type="fort", count=5?, ammo=15?, item="gun-turret"?}  今いる所のまわりの空いた升へ、近い順にタレットを置いて弾を入れる。
-- 襲われてから場所を決めて置くと、木を切る間に倒された（第 58 話）
local FORT_AMMO = { "uranium-rounds-magazine", "piercing-rounds-magazine", "firearm-magazine" }
local FORT_EVERY = 10
handlers.fort = function(c, task)
  local item, want, each = task.item or "gun-turret", task.count or 5, task.ammo or 15
  local proto = prototypes.item[item] and prototypes.item[item].place_result
  if not proto or (proto.type ~= "ammo-turret" and proto.type ~= "electric-turret") then return finish(task, false, item .. " is not a turret") end
  task.placed, task.rounds = task.placed or 0, task.rounds or 0
  local function done(why)
    finish(task, task.placed > 0 and (proto.type ~= "ammo-turret" or task.rounds > 0), string.format("placed %d of %d %s around you, %d magazines in them%s", task.placed, want, item, task.rounds, why or ""))
  end
  if task.placed >= want then return done() end
  if task.next and game.tick < task.next then return end
  if c.get_item_count(item) == 0 then return done("; no more " .. item) end
  local s, best = c.surface, nil
  local cx, cy = math.floor(c.position.x), math.floor(c.position.y)
  for dx = -8, 8 do
    for dy = -8, 8 do
      local q = { x = cx + dx, y = cy + dy }
      local d = dist(q, c.position)
      if d <= c.build_distance and (not best or d < best.d)
        and s.can_place_entity { name = proto.name, position = q, force = c.force, build_check_type = defines.build_check_type.manual }
        -- 1 マス空けて、自分が閉じ込められないようにする
        and s.count_entities_filtered { type = proto.type, position = q, radius = 2.9, limit = 1 } == 0 then
        best = { x = q.x, y = q.y, d = d }
      end
    end
  end
  if not best then return done("; no more room near you") end
  local e = s.create_entity { name = proto.name, position = best, force = c.force, raise_built = true }
  if not e then return done("; create failed") end
  spend_on(c, e, item, 1)
  task.placed, task.next = task.placed + 1, game.tick + FORT_EVERY
  if proto.type ~= "ammo-turret" then return end
  for _, name in ipairs(FORT_AMMO) do
    local n = math.min(each, c.get_main_inventory().get_item_count(name))
    if n > 0 then
      local put = e.insert { name = name, count = n }
      if put > 0 then c.get_main_inventory().remove { name = name, count = put } end
      task.rounds = task.rounds + put
      return
    end
  end
end

-- place に書いた、置いた後の設定（filter・recipe・bar など）
function apply_settings(e, task)
  local kind = e.type == "entity-ghost" and e.ghost_type or e.type
  -- filter: フィルター付きインサーター・分配器の 1 枠目（例 "coal"）
  if kind == "splitter" then
    set_splitter(e, task)
  elseif task.filter then
    if kind == "inserter" then e.use_filters = true end
    local want = type(task.filter) == "table" and task.filter or { task.filter }
    for i = 1, e.filter_slot_count do e.set_filter(i, want[i]) end
  end
  if task.recipe and kind == "assembling-machine" then e.set_recipe(task.recipe) end
  -- 液体の口の向きは、レシピが決まるまで捨てられる（第 32 話）
  if task.direction and kind == "assembling-machine" then e.direction = defines.direction[task.direction] end
  if task.mirror ~= nil then e.mirroring = task.mirror end
  if task.bar and e.get_inventory(defines.inventory.chest) then e.get_inventory(defines.inventory.chest).set_bar(task.bar + 1) end
end

-- ghost: place と同じ書き方で、ロボットに建ててもらう印を置く。歩かず、手持ちも減らない。遅いベルトなどの上なら置き換えを頼む
handlers.ghost = function(c, task)
  local p = pos_of(task.position)
  local name = resolve_place(task)
  if not name then return finish(task, false, "unknown entity " .. tostring(task.name)) end
  local s, dir = surface_of(c, task), task.direction and defines.direction[task.direction] or defines.direction.north
  if not c.force.is_chunk_charted(s, { math.floor(p.x / 32), math.floor(p.y / 32) }) then return finish(task, false, "not charted yet: " .. serpent.line(p)) end
  local where = name .. " at " .. serpent.line(p)
  -- 印には箱の上限を付けられないので、ロボットが建てた時に付ける
  if task.bar then
    storage.ghost_bars = storage.ghost_bars or {}
    storage.ghost_bars[s.name .. " " .. p.x .. " " .. p.y] = task.bar
  end
  local same = s.find_entities_filtered { name = name, position = p, radius = 0.1, force = c.force, limit = 1 }[1]
  if same and same.direction == dir then
    apply_settings(same, task)
    return finish(task, true, "already there: " .. where)
  end
  if same and turn_to(same, dir, task.underground) then
    if same.to_be_deconstructed() then same.cancel_deconstruction(c.force) end
    apply_settings(same, task)
    return finish(task, true, "turned " .. where)
  end
  local g = s.find_entities_filtered { ghost_name = name, position = p, radius = 0.1, force = c.force, limit = 1 }[1]
  if g and g.direction == dir then
    apply_settings(g, task)
    return finish(task, true, "already marked: " .. where)
  end
  local old, cleared = replaceable_at(s, c.force, name, p, dir), nil
  if old and old.type ~= "entity-ghost" and old.direction == dir then
    -- 撤去の印が付いた物には、置き換えを頼めない
    if old.to_be_deconstructed() then old.cancel_deconstruction(c.force) end
    if old.order_upgrade { target = name, force = c.force } then
      -- 置き換えた機械は前のレシピを引き継ぐので、今の機械のうちに替える（第 58 話）
      if task.recipe and old.type == "assembling-machine" then pcall(change_recipe, c, old, task.recipe) end
      return finish(task, true, "upgrade marked: " .. old.name .. " -> " .. where .. beyond_robots(c, task, p))
    end
    -- ベルトから地下ベルトなど、種類の違う物は、片付けてから建ててもらう
    old.order_deconstruction(c.force)
    cleared = old
  end
  local ask = task.underground == "output" and (dir + 8) % 16 or dir
  local box = prototypes.entity[name].collision_box
  local r = math.max(box.right_bottom.x, box.right_bottom.y)
  local area = { { p.x - r, p.y - r }, { p.x + r, p.y + r } }
  local plants = s.find_entities_filtered { type = { "tree", "simple-entity" }, area = area }
  -- 木と岩だけがふさいでいるなら、切ってもらう印も一緒に付ける
  local only_plants = #plants > 0
  for _, o in pairs(s.find_entities_filtered { area = area, force = c.force }) do
    if o.type ~= "character" and not o.type:find("robot$") then only_plants = false end
  end
  if not s.can_place_entity { name = name, position = p, direction = ask, force = c.force, build_check_type = defines.build_check_type.manual_ghost, forced = only_plants or cleared ~= nil } then
    if cleared then cleared.cancel_deconstruction(c.force) end
    return finish(task, false, "cannot mark " .. where)
  end
  local e = s.create_entity { name = "entity-ghost", inner_name = name, position = p, direction = dir, force = c.force, type = task.underground }
  if not e then return finish(task, false, "create failed") end
  apply_settings(e, task)
  for _, t in pairs(plants) do t.order_deconstruction(c.force) end
  finish(task, true, "marked " .. where .. (cleared and " (after removing " .. cleared.name .. ")" or "") .. beyond_robots(c, task, p))
end

-- build_wait: {type="build_wait", ticks=3600?, position?, radius?}  印（ghost・置き換え・撤去）が全部片付くまで待つ。材料のある分が建ち終わったら、残りと足りない物を出して終わる。position を付けると半径の中だけ
-- unbuild: {type="unbuild", on="つむぎ号", position, name?}  印なら消し、建っている物なら撤去の印を付ける（本体が片付けて荷物に戻す）
handlers.unbuild = function(c, task)
  local s = surface_of(c, task)
  for _, e in pairs(s.find_entities_filtered { position = pos_of(task.position), radius = 0.8, force = c.force }) do
    if e.type ~= "space-platform-hub" and e.type ~= "fire" and e.type ~= "stream" and e.type ~= "corpse" and (not task.name or e.name == task.name or (e.type == "entity-ghost" and e.ghost_name == task.name)) then
      local what = (e.type == "entity-ghost" or e.type == "tile-ghost") and "mark removed: " .. e.ghost_name or "marked for removal: " .. e.name
      local ok = true
      if e.type == "entity-ghost" or e.type == "tile-ghost" then e.destroy() else ok = e.order_deconstruction(c.force) end
      return finish(task, ok, what .. " at " .. serpent.line(task.position) .. beyond_robots(c, task, e.valid and e.position or pos_of(task.position)))
    end
  end
  local p = pos_of(task.position)
  local tile = s.get_tile(math.floor(p.x), math.floor(p.y))
  if tile.name == "space-platform-foundation" and (not task.name or task.name == tile.name) then
    return finish(task, tile.order_deconstruction(c.force) ~= nil, "marked for removal: " .. tile.name .. " at " .. serpent.line(task.position))
  end
  finish(task, false, "no entity at " .. serpent.line(task.position))
end

-- clear: {type="clear", area={{x1,y1},{x2,y2}} か position と radius, name?, items?, cancel?}  建設ロボットに撤去を頼む。
-- items=true は床に落ちている物だけを拾ってもらう。name がなければ木と岩を全部。name を付けると、その名前の物（建物も可）だけ。cancel=true で頼んだ印を取り消す
handlers.clear = function(c, task)
  local s, platform = surface_of(c, task)
  if not task.area and not task.position then return finish(task, false, "clear needs area or position") end
  local at = task.area and { area = task.area } or { position = pos_of(task.position), radius = task.radius or 5 }
  local q = { area = at.area, position = at.position, radius = at.radius, name = task.name, to_be_deconstructed = task.cancel or false }
  if task.items then q.type, q.name = "item-entity", nil elseif not task.name then q.type = { "tree", "simple-entity" } end
  local n, outside, where = 0, 0, nil
  for _, e in pairs(s.find_entities_filtered(q)) do
    local natural = e.type == "tree" or (e.type == "simple-entity" and e.prototype.count_as_rock_for_filtered_deconstruction)
    if task.items or natural or (task.name and e.force == c.force and e.type ~= "character") then
      if task.cancel then
        e.cancel_deconstruction(c.force)
        n = n + 1
      elseif not platform and #s.find_logistic_networks_by_construction_area(e.position, c.force) == 0 then
        outside, where = outside + 1, where or e.position
      elseif e.order_deconstruction(c.force) then
        n = n + 1
      end
    end
  end
  local msg = (task.cancel and "cancelled " or "marked for removal: ") .. n
  if outside > 0 then msg = msg .. string.format("; %d out of robot range, e.g. (%.0f, %.0f): use mine or add a roboport", outside, where.x, where.y) end
  finish(task, n > 0, n + outside > 0 and msg or "nothing to clear there")
end

local function per_minute(e)
  local rc = e.type == "assembling-machine" and e.get_recipe() or e.type == "furnace" and (e.get_recipe() or e.previous_recipe and e.previous_recipe.name)
  if type(rc) == "string" or rc and rc.object_name == "LuaRecipePrototype" then rc = e.force.recipes[type(rc) == "string" and rc or rc.name] end
  local p = rc and rc.products[1]
  if not p or not p.amount then return end
  return e.crafting_speed * 60 / rc.energy * p.amount * (1 + e.productivity_bonus), p.name
end

-- module: {type="module", position, item, count?}  機械のモジュールの枠を手持ちの item で埋める。前のモジュールは持ち物に戻す
-- on を付けるとプラットフォームの機械に印を付け、本体が荷物から挿す
handlers.module = function(c, task)
  local e
  if task.on then
    for _, x in pairs(surface_of(c, task).find_entities_filtered { position = pos_of(task.position), radius = 0.8, force = c.force }) do
      if x.type ~= "entity-ghost" and x.get_module_inventory() then e = x end
    end
  else
    e = find_target_entity(c, task)
  end
  local inv = e and e.get_module_inventory()
  if not inv or #inv == 0 then return finish(task, false, "no module slots at " .. serpent.line(task.position)) end
  local item = prototypes.item[task.item or ""]
  if not item or item.type ~= "module" then return finish(task, false, tostring(task.item) .. " is not a module") end
  if task.on then
    local ask, out, left = {}, {}, task.count or #inv
    for i = 1, #inv do
      local st = inv[i]
      if left > 0 and not (st.valid_for_read and st.name == task.item) then
        if st.valid_for_read then
          out[#out + 1] = { id = { name = st.name, quality = st.quality.name }, items = { in_inventory = { { inventory = inv.index, stack = i - 1, count = 1 } } } }
        end
        ask[#ask + 1] = { inventory = inv.index, stack = i - 1, count = 1 }
        left = left - 1
      end
    end
    if #ask == 0 then return finish(task, true, "already full of " .. task.item .. ": " .. e.name) end
    if e.item_request_proxy then e.item_request_proxy.destroy() end
    local x = e.surface.create_entity { name = "item-request-proxy", position = e.position, force = c.force, target = e,
      modules = { { id = { name = task.item, quality = "normal" }, items = { in_inventory = ask } } }, removal_plan = out }
    return finish(task, x ~= nil, string.format("marked %d %s for %s", #ask, task.item, e.name) .. beyond_robots(c, task, e.position))
  end
  if not reach_or_walk(c, task, e) then return end
  local want, put, back = math.min(task.count or #inv, #inv), 0, {}
  local before = per_minute(e)
  local slots = {}
  for i = 1, #inv do
    if inv[i].valid_for_read and inv[i].name == task.item then want = want - 1 else slots[#slots + 1] = i end
  end
  table.sort(slots, function(a, b)
    local fa, fb = not inv[a].valid_for_read, not inv[b].valid_for_read
    if fa ~= fb then return fa end
    return a < b
  end)
  for _, i in ipairs(slots) do
    if put >= want or c.get_item_count(task.item) == 0 then break end
    if not inv[i].can_set_stack { name = task.item, count = 1 } then break end
    local old = inv[i].valid_for_read and inv[i].name
    if old and c.insert(inv[i]) == 0 then break end
    if inv[i].set_stack { name = task.item, count = 1 } and inv[i].valid_for_read and inv[i].name == task.item then
      c.remove_item { name = task.item, count = 1 }
      put = put + 1
      if old then back[old] = (back[old] or 0) + 1 end
    elseif old then
      inv[i].set_stack { name = old, count = 1 }
      c.remove_item { name = old, count = 1 }
      break
    else
      break
    end
  end
  local o = {}
  for n, k in pairs(back) do o[#o + 1] = k .. " " .. n end
  local after, made = per_minute(e)
  local rate = before and after and string.format("; %s %.1f -> %.1f/min at full speed", made, before, after) or ""
  finish(task, put >= want, string.format("put %d %s into %s (%d/%d slots)%s%s%s", put, task.item, e.name, inv.get_item_count(task.item), #inv, rate,
    #o > 0 and ", took back " .. table.concat(o, ", ") or "", put < want and "; stopped: none left in hand, or this machine or recipe does not accept it" or ""))
end

-- chest_request: {type="chest_request", position, item, count}  要求チェストにロボットが運ぶ品と数を決める（count 0 で取り消し）
handlers.chest_request = function(c, task)
  local e = surface_of(c, task).find_entities_filtered { position = pos_of(task.position), radius = 0.8, type = "logistic-container", force = c.force, limit = 1 }[1]
  local point = e and e.get_requester_point()
  if not point then return finish(task, false, "no requester chest at " .. serpent.line(task.position)) end
  if not prototypes.item[task.item or ""] then return finish(task, false, "no item " .. tostring(task.item)) end
  local sec = point.get_section(1) or point.add_section()
  local at, free
  for i = 1, sec.filters_count + 1 do
    local v = i <= sec.filters_count and sec.get_slot(i).value
    if v and v.name == task.item then at = i elseif not v and not free then free = i end
  end
  if task.count == 0 then
    if at then sec.clear_slot(at) end
  else
    sec.set_slot(at or free, { value = { type = "item", name = task.item, quality = "normal", comparator = "=" }, min = task.count or 20 })
  end
  local o = {}
  for i = 1, sec.filters_count do
    local v = sec.get_slot(i)
    if v.value then o[#o + 1] = v.value.name .. " " .. (v.min or 0) end
  end
  local net = e.logistic_network
  local seen = not net and "outside every logistic network" or string.format("network holds %d %s, free logistic robots %d/%d",
    net.get_item_count(task.item) - e.get_item_count(task.item), task.item, net.available_logistic_robots, net.all_logistic_robots)
  finish(task, net ~= nil, e.name .. " requests: " .. (#o > 0 and table.concat(o, ", ") or "none") .. "; " .. seen)
end

-- pad_request: {type="pad_request", position, item, count}  着陸パッドが宇宙から取り寄せる品と数を決める（count 0 で取り消し）
handlers.pad_request = function(c, task)
  local e = surface_of(c, task).find_entities_filtered { position = pos_of(task.position), radius = 5, type = "cargo-landing-pad", force = c.force, limit = 1 }[1]
  if not e then return finish(task, false, "no cargo landing pad at " .. serpent.line(task.position)) end
  if not prototypes.item[task.item or ""] then return finish(task, false, "no item " .. tostring(task.item)) end
  local point = e.get_logistic_point()[1]
  local sec = point.get_section(1) or point.add_section()
  local at, free
  for i = 1, sec.filters_count + 1 do
    local v = sec.get_slot(i).value
    if v and v.name == task.item then at = i elseif not v and not free then free = i end
  end
  if task.count == 0 then
    if at then sec.clear_slot(at) end
  else
    sec.set_slot(at or free, { value = { type = "item", name = task.item, quality = "normal", comparator = "=" }, min = task.count or 100 })
  end
  local o = {}
  for i = 1, sec.filters_count do
    local v = sec.get_slot(i)
    if v.value then o[#o + 1] = v.value.name .. " " .. (v.min or 0) end
  end
  finish(task, true, "landing pad requests: " .. (#o > 0 and table.concat(o, ", ") or "none"))
end

-- clear_ghosts: {type="clear_ghosts", position, radius, name?}  建て直し待ちの印を消す（壊されたタレットの跡など）
handlers.clear_ghosts = function(c, task)
  if not task.position then return finish(task, false, "clear_ghosts needs position (and radius)") end
  local n = 0
  for _, g in pairs(surface_of(c, task).find_entities_filtered { type = task.on and { "entity-ghost", "tile-ghost" } or "entity-ghost", force = c.force, position = pos_of(task.position), radius = task.radius or 10 }) do
    if not task.name or g.ghost_name == task.name then
      g.destroy()
      n = n + 1
    end
  end
  if task.on then
    -- 足場の撤去の印は、印の実体ではなくタイルに付いている
    for _, e in pairs(surface_of(c, task).find_entities_filtered { type = "deconstructible-tile-proxy", position = pos_of(task.position), radius = task.radius or 10 }) do
      e.surface.get_tile(e.position).cancel_deconstruction(c.force)
      n = n + 1
    end
  end
  finish(task, n > 0, n > 0 and "cleared " .. n .. " marks" or "no marks near " .. serpent.line(task.position))
end

-- 宇宙へ行く時に空でないといけない枠。防具と銃は持って行ける（ゲームの決まり）
local function carried(c)
  local out = {}
  for _, k in ipairs { "character_main", "character_ammo", "character_trash" } do
    local inv = c.get_inventory(defines.inventory[k])
    if inv then
      for i = 1, #inv do if inv[i].valid_for_read then out[#out + 1] = inv[i] end end
    end
  end
  return out
end

-- stow: {type="stow", position}  持ち物と弾を全部その箱に預ける。宇宙へ行く前に使う
handlers.stow = function(c, task)
  local e = find_target_entity(c, task)
  local inv = e and (e.get_inventory(defines.inventory.chest))
  if not inv then return finish(task, false, "no chest at " .. serpent.line(task.position)) end
  if not reach_or_walk(c, task, e) then return end
  local n = 0
  for _, st in ipairs(carried(c)) do
    local put = inv.insert(st)
    n = n + put
    if put >= st.count then st.clear() elseif put > 0 then st.count = st.count - put end
  end
  local left = #carried(c)
  finish(task, left == 0, "stowed " .. n .. " items" .. (left > 0 and "; the chest is full, " .. left .. " stacks left. stow them in another chest" or ""))
end

local function platform_named(c, name)
  for _, pf in pairs(c.force.platforms) do if pf.valid and pf.name == name and pf.hub then return pf end end
end

-- board: {type="board", position, platform}  発射台のロケットに乗って、上にいるプラットフォームへ行く。積んである荷物も一緒に届く
handlers.board = function(c, task)
  if task.flying then
    if c.hub then return finish(task, true, "aboard " .. task.platform) end
    task.left = task.left - 1
    if task.left <= 0 then finish(task, false, "did not arrive at " .. task.platform) end
    return
  end
  if not c.force.unlock_travel_to_space_platforms then return finish(task, false, "locked: research the first planet to travel to space") end
  local e = c.surface.find_entities_filtered { position = pos_of(task.position), radius = 5, type = "rocket-silo", limit = 1 }[1]
  if not e then return finish(task, false, "no rocket silo at " .. serpent.line(task.position)) end
  local pf = platform_named(c, task.platform)
  if not pf then return finish(task, false, "no space platform named " .. tostring(task.platform)) end
  if not pf.space_location or not c.surface.planet or pf.space_location.name ~= c.surface.planet.name then
    return finish(task, false, pf.name .. " is not in orbit here")
  end
  if c.crafting_queue_size > 0 then return finish(task, false, "still crafting by hand") end
  local held = carried(c)
  if #held > 0 then
    return finish(task, false, #held .. " stacks in the inventory; only armor and guns can go to space. stow the rest in a chest, or send it as rocket cargo")
  end
  if not reach_or_walk(c, task, e) then return end
  if e.rocket_silo_status ~= defines.rocket_silo_status.rocket_ready then
    return finish(task, false, "rocket is not ready (parts " .. e.rocket_parts .. ")")
  end
  if not e.launch_rocket({ type = defines.cargo_destination.station, station = pf.hub }, c) then return finish(task, false, "launch failed") end
  task.flying, task.left = true, 7200
end

-- 本体からタレットへ、腕が渡せる弾の名前。フィルターのない腕があれば nil（どれでも渡せる）
local function ammo_handed(pf)
  local names, arms = {}, 0
  for _, e in pairs(pf.surface.find_entities_filtered { type = "inserter", force = pf.force }) do
    local to = e.drop_target
    if to and to.type == "ammo-turret" and e.pickup_target == pf.hub then
      arms = arms + 1
      local any = e.inserter_filter_mode ~= "whitelist"
      local set = 0
      for i = 1, e.filter_slot_count do
        local f = e.get_filter(i)
        if f then
          set = set + 1
          names[type(f.name) == "string" and f.name or f.name.name] = true
        end
      end
      if any or set == 0 then return end
    end
  end
  return arms > 0 and names or nil
end

-- タレットが撃てる弾の数と、積んであるのに渡せない弾の数
local function ammo_on(pf)
  local handed, idle = ammo_handed(pf), {}
  local function count(inv, all)
    local n = 0
    for _, x in pairs(inv and inv.get_contents() or {}) do
      if prototypes.item[x.name].type == "ammo" then
        if all or not handed or handed[x.name] then n = n + x.count else idle[#idle + 1] = x.name .. " " .. x.count end
      end
    end
    return n
  end
  local n = count(pf.hub.get_inventory(defines.inventory.hub_main), false)
  for _, t in pairs(pf.surface.find_entities_filtered { type = "ammo-turret" }) do n = n + count(t.get_inventory(defines.inventory.turret_ammo), true) end
  return n, table.concat(idle, ", ")
end

-- 長さ 15000 の航路（ナウヴィスとヴルカヌスの間）を飛ぶ時の目安。飛んだ記録がない船に使う。
-- 弾は 250 個で足りなくなり、387 個で無傷だった（第 52 話）。燃料と酸化剤は約 6200 ずつ使う
local TRIP_BASE = { length = 15000, ammo = 350, kits = 30, fuel = 8500, oxidizer = 8500 }
local TRIP_SPARE = 1.3

-- 推進剤は、推進機の中身と、荷物の材料から作れる分（材料 2 と氷 0.5 で 75）を足して数える
local function trip_stock(pf)
  local have = {}
  for _, t in pairs(pf.surface.find_entities_filtered { type = "thruster", force = pf.force }) do
    for k, v in pairs(t.get_fluid_contents()) do have[k] = (have[k] or 0) + v end
  end
  return {
    fuel = (have["thruster-fuel"] or 0) + pf.hub.get_item_count("carbon") / 2 * 75,
    oxidizer = (have["thruster-oxidizer"] or 0) + pf.hub.get_item_count("iron-ore") / 2 * 75,
    tank = (have["thruster-fuel"] or 0) + (have["thruster-oxidizer"] or 0),
    ammo = (ammo_on(pf)),
    idle_ammo = select(2, ammo_on(pf)),
    kits = pf.hub.get_item_count("repair-pack"),
  }
end

-- from から to までの一番短い航路。長さと、途中で出る小惑星の名前を返す
local function route(from, to)
  local best, todo = { [from] = { length = 0, rocks = {} } }, { from }
  while #todo > 0 do
    local at = table.remove(todo, 1)
    for _, k in pairs(prototypes.space_connection) do
      local nxt = k.from.name == at and k.to.name or k.to.name == at and k.from.name
      local l = best[at].length + k.length
      if nxt and (not best[nxt] or l < best[nxt].length) then
        local rocks = {}
        for r in pairs(best[at].rocks) do rocks[r] = true end
        for _, d in pairs(k.asteroid_spawn_definitions or {}) do
          if d.type == "entity" then rocks[d.asteroid] = true end
        end
        best[nxt] = { length = l, rocks = rocks }
        todo[#todo + 1] = nxt
      end
    end
  end
  return best[to]
end

-- その星まで飛ぶのに要る数。この船が飛んだ時に減った数（最近の 3 回の多い方）を、航路の長さに合わせて伸ばす。
-- 1 回ごとのばらつきが大きいので、少なく済んだ記録では目安を下げない
local function trip_need(pf, to, from)
  from = from or pf.space_location and pf.space_location.name
  local way = from and route(from, to)
  if not way then return end
  local need = { length = way.length, rocks = {}, flown = 0 }
  local known = {}
  for _, t in pairs(storage.flights or {}) do
    if t.ship == pf.name then
      need.flown = need.flown + 1
      for r in pairs(t.rocks) do known[r] = true end
    end
  end
  for _, k in pairs { "ammo", "kits", "fuel", "oxidizer" } do
    local base, used = TRIP_BASE[k] / TRIP_BASE.length, nil
    for _, t in pairs(storage.flights or {}) do
      if t.ship == pf.name and t[k] then used = math.max(used or 0, t[k] / t.length) end
    end
    need[k] = math.ceil(way.length * (used and math.max(base, used * TRIP_SPARE) or base))
  end
  need.kits = math.max(need.kits, TRIP_BASE.kits)
  -- 推進機は燃料と酸化剤を同じ量だけ使う。鉄鉱石は弾にもなるので、減った数からは出せない
  need.oxidizer = math.max(need.oxidizer, need.fuel)
  if need.flown == 0 then known = route("nauvis", "vulcanus").rocks end
  for r in pairs(way.rocks) do if not known[r] then need.rocks[#need.rocks + 1] = r end end
  table.sort(need.rocks)
  return need
end

local function trip_done(pf, task)
  local now, was = trip_stock(pf), task.stock
  if not (was and task.length and task.length > 0) then return end
  storage.flights = storage.flights or {}
  local t = { ship = pf.name, length = task.length, rocks = task.rocks }
  for _, k in pairs { "ammo", "kits", "fuel" } do t[k] = math.max(0, was[k] - now[k]) end
  table.insert(storage.flights, 1, t)
  local n = 0
  for i = #storage.flights, 1, -1 do
    if storage.flights[i].ship == pf.name then n = n + 1 end
  end
  for i = #storage.flights, 1, -1 do
    if n > 3 and storage.flights[i].ship == pf.name then table.remove(storage.flights, i) n = n - 1 end
  end
  return string.format("; used over a route of %d: magazines %d, repair packs %d, fuel %.0f (net of what was made on the way; kept for the next estimate)", t.length, t.ammo, t.kits, t.fuel)
end

-- 片道に足りない燃料・酸化剤
local function short_of_fuel(pf, have, need)
  local why = {}
  local function check(name, n, want, item)
    if n < want then why[#why + 1] = string.format("%s with the %s aboard makes %.0f, want %d", name, item, n, want) end
  end
  check("thruster-fuel", have.fuel, need.fuel, "carbon")
  check("thruster-oxidizer", have.oxidizer, need.oxidizer, "iron-ore")
  local ice = pf.hub.get_item_count("ice")
  if have.tank + ice * 150 < (need.fuel + need.oxidizer) * 0.75 then why[#why + 1] = "ice " .. ice .. " is too little for the propellants" end
  return why
end

-- 捨てる欄に残った荷物。残っている間、船は出発しない
local function in_trash(pf)
  local o = {}
  for _, x in pairs(pf.hub.get_inventory(defines.inventory.hub_trash).get_contents()) do o[#o + 1] = x.name .. " " .. x.count end
  return #o > 0 and table.concat(o, ", ")
end

-- 出発できないわけ。傷んだ設備・建っていない設備・足りないリペアキット
local function not_ready(pf, to)
  local why, hurt = {}, {}
  for _, e in pairs(pf.surface.find_entities_filtered { force = pf.force }) do
    if e.health and e.get_health_ratio() < 1 then hurt[#hurt + 1] = string.format("%s (%g, %g) %.0f/%.0f", e.name, e.position.x, e.position.y, e.health, e.max_health) end
  end
  if #hurt > 0 then why[#why + 1] = #hurt .. " damaged: " .. table.concat(hurt, ", ", 1, math.min(5, #hurt)) end
  local ghosts = pf.surface.count_entities_filtered { type = { "entity-ghost", "tile-ghost" } }
  if ghosts > 0 then why[#why + 1] = ghosts .. " not built yet" end
  local have, need = trip_stock(pf), trip_need(pf, to)
  if not need then return "no route from " .. pf.space_location.name .. " to " .. to end
  if have.kits < need.kits then why[#why + 1] = have.kits .. " repair packs, want " .. need.kits end
  if have.ammo < need.ammo then why[#why + 1] = have.ammo .. " magazines, want " .. need.ammo .. (have.idle_ammo ~= "" and " (not counted: " .. have.idle_ammo .. ", no arm hands it to a turret; change the arm filters)" or "") end
  local trash = in_trash(pf)
  if trash then why[#why + 1] = "trash slots hold " .. trash .. " (hub_untrash puts it back)" end
  for _, w in ipairs(short_of_fuel(pf, have, need)) do why[#why + 1] = w end
  return #why > 0 and table.concat(why, "; ")
end

-- ロケット 1 本で上がる重さ
local ROCKET_LIFT = 1000000

-- 足りない分が「積み始める最小の数」より少ないと、いつまでも積まれない（第 80 話）
local function remainder_note(pf, task, cap)
  local count = task.count or 100
  local left = count - pf.hub.get_item_count(task.item)
  local least = task.lot or math.min(count, cap)
  if count == 0 or left <= 0 or left >= least then return "" end
  return string.format(". WARNING: only %d are missing, fewer than the %d a rocket starts loading at, so nothing is sent; give lot <= %d", left, least, left)
end

-- hub_request: {type="hub_request", platform, item, count, from?, lot?, exact?}  船が from の軌道にいる間、発射台がロボットで積んで自分で打ち上げる（count 0 で取り消し）。
-- lot は積み始める最小の数。exact=true は count より多く積ませない（船の持つ数が count を超えると、余りは捨てる欄へ移る）
handlers.hub_request = function(c, task)
  local pf = platform_named(c, task.platform)
  if not pf or not pf.hub then return finish(task, false, "no space platform named " .. tostring(task.platform)) end
  if not prototypes.item[task.item or ""] then return finish(task, false, "no item " .. tostring(task.item)) end
  local from = task.from or "nauvis"
  local ground = game.planets[from] and game.planets[from].surface
  local silos = ground and ground.find_entities_filtered { type = "rocket-silo", force = c.force } or {}
  if #silos == 0 then return finish(task, false, "no rocket silo on " .. from) end
  local point = pf.hub.get_logistic_point(defines.logistic_member_index.space_platform_hub_requester)
  local sec
  for _, s in pairs(point.sections) do if s.is_manual then sec = s break end end
  sec = sec or point.add_section()
  local at, free
  for i = 1, sec.filters_count + 1 do
    local v = sec.get_slot(i).value
    if v and v.name == task.item then at = i elseif not v and not free then free = i end
  end
  if task.count == 0 then
    if at then sec.clear_slot(at) end
  else
    local count = task.count or 100
    -- 決めておかないと、1 便ぶんに足りない注文は積まれない（第 52 話）
    local lot = task.lot or count * prototypes.item[task.item].weight < ROCKET_LIFT and count or nil
    sec.set_slot(at or free, { value = { type = "item", name = task.item, quality = "normal", comparator = "=" }, min = count, max = task.exact and count or nil, minimum_delivery_count = lot, import_from = from })
  end
  local o = {}
  for i = 1, sec.filters_count do
    local v = sec.get_slot(i)
    if v.value then o[#o + 1] = v.value.name .. " " .. (v.min or 0) end
  end
  -- 取り寄せが残っていない発射台は、手で積む時にロボットが混ぜないように戻す
  for _, e in pairs(silos) do e.use_transitional_requests = #o > 0 end
  local net = ground.find_logistic_network_by_position(silos[1].position, c.force)
  local cap = math.floor(ROCKET_LIFT / prototypes.item[task.item].weight)
  local odd = from ~= "nauvis" and (task.count or 100) % cap > 0
  finish(task, true, string.format("%s requests from %s: %s; %s there holds %d %s", pf.name, from, #o > 0 and table.concat(o, ", ") or "none",
    net and "the robot network" or "NO robot network at the silo, it", net and net.get_item_count(task.item) or 0, task.item)
    .. (odd and string.format(". WARNING: one rocket carries %d; whatever the ship did not ask for falls back to %s and lies there in a box. ask for a multiple of %d", cap, from, cap) or "")
    .. remainder_note(pf, task, cap))
end

-- fly: {type="fly", platform, to, wait?, force?, until_ready?}  プラットフォームを別の星へ飛ばす。wait=false なら出発だけ見て終わる。
-- 傷やキットの不足があれば出発しない。force=true でそのまま飛ばす。until_ready はそろうのを待つ tick
handlers.fly = function(c, task)
  local pf = platform_named(c, task.platform)
  if not pf then return finish(task, false, "no space platform named " .. tostring(task.platform)) end
  local S = defines.space_platform_state
  if not task.started then
    if not prototypes.space_location[task.to or ""] or not c.force.is_space_location_unlocked(task.to) then
      return finish(task, false, tostring(task.to) .. " is not discovered")
    end
    if pf.space_location and pf.space_location.name == task.to then return finish(task, true, "already at " .. task.to) end
    if pf.surface.count_entities_filtered { type = "thruster", force = c.force } == 0 then return finish(task, false, "no thruster on " .. pf.name) end
    if task.look_at and game.tick < task.look_at then return end
    local why = pf.space_location and not task.force and not_ready(pf, task.to)
    if why then
      task.give_up = task.give_up or game.tick + (task.until_ready or 0)
      if game.tick < task.give_up then
        task.look_at = game.tick + 60
        return
      end
      return finish(task, false, pf.name .. " is not ready to leave (" .. why .. "). Load what is missing and wait for the hub to repair, or add \"force\": true")
    end
    local way = pf.space_location and route(pf.space_location.name, task.to)
    if way then task.stock, task.length, task.rocks = trip_stock(pf), way.length, way.rocks end
    task.off_route = pf.schedule and #pf.schedule.records > 1
    pf.schedule = { current = 1, records = { { station = task.to } } }
    pf.paused = false
    task.started, task.still, task.ammo = game.tick, 0, (ammo_on(pf))
    return
  end
  if pf.space_location and pf.space_location.name == task.to then
    return finish(task, true, string.format("%s arrived at %s in %.0f s; magazines %d -> %d (hub + turrets)", pf.name, task.to, (game.tick - task.started) / 60, task.ammo, (ammo_on(pf))) .. (trip_done(pf, task) or "") .. (task.off_route and "; its automatic route was cleared, set it again with route" or ""))
  end
  if pf.state == S.no_path then return finish(task, false, "no route to " .. task.to) end
  task.still = pf.speed > 0.05 and 0 or task.still + 1
  local where = pf.space_connection and string.format("%.0f%% of the way on %s", pf.distance * 100, pf.space_connection.name) or "still at " .. pf.space_location.name
  if task.still > 1800 then
    local trash = in_trash(pf)
    return finish(task, false, pf.name .. " is not moving (" .. where .. "); " .. (trash and "trash slots hold " .. trash .. ", clear them with hub_untrash" or "check fuel and oxidizer with act.py platform"))
  end
  if task.wait == false and pf.space_connection and pf.speed > 0.05 then return finish(task, true, pf.name .. " departed for " .. task.to) end
end

-- route: {type="route", platform, item, count, from, to, ammo?, one_way?, off?}  from で item を count 個積んだら to へ飛び、降ろし終えたら from へ戻るのを、ひとりでに繰り返す。
-- どちらの出発も、弾・キット・推進剤の材料がその先の分そろうまで待つ。弾とキットは to（補給のできる側）で往復の分を積む。
-- one_way=true なら to でも片道の分で出る（船の上で弾を作れる時）。弾の品は ammo で決める。省くと、持っている数と注文の多い方で選ぶ
handlers.route = function(c, task)
  local pf = platform_named(c, task.platform)
  if not pf or not pf.hub then return finish(task, false, "no space platform named " .. tostring(task.platform)) end
  if task.off then
    pf.schedule = nil
    return finish(task, true, pf.name .. ": automatic route cleared")
  end
  if not prototypes.item[task.item or ""] or (task.count or 0) < 1 then return finish(task, false, "route needs item and count") end
  for _, at in pairs { task.from or "", task.to or "" } do
    if not game.planets[at] or not c.force.is_space_location_unlocked(at) then return finish(task, false, "route needs from and to: " .. at .. " is not a planet you can reach") end
  end
  local out, back = trip_need(pf, task.to, task.from), trip_need(pf, task.from, task.to)
  if not out or not back or out.length == 0 then return finish(task, false, "no route between them") end
  local ammo, handed, asked = nil, ammo_handed(pf), {}
  for _, sec in pairs(pf.hub.get_logistic_point(defines.logistic_member_index.space_platform_hub_requester).sections) do
    for _, v in pairs(sec.filters) do if v.value and v.value.name then asked[v.value.name] = math.max(asked[v.value.name] or 0, v.min or 0) end end
  end
  for name, it in pairs(prototypes.get_item_filtered { { filter = "type", type = "ammo" } }) do
    if it.ammo_category.name == "bullet" and (not handed or handed[name]) and (not task.ammo or task.ammo == name) then
      local n = math.max(pf.hub.get_item_count(name), asked[name] or 0)
      if not ammo or n > ammo.n then ammo = { name = name, n = n } end
    end
  end
  if not ammo then return finish(task, false, "no arm hands " .. (task.ammo or "bullets") .. " from the hub to a turret") end
  local both = task.one_way and 0 or 1
  local want_ammo, want_kits = back.ammo + out.ammo * both, back.kits + out.kits * both
  local function at_least(item, n, sign)
    return { type = "item_count", compare_type = "and", condition = { first_signal = { type = "item", name = item }, comparator = sign or ">=", constant = math.ceil(n) } }
  end
  local function supplies(leg, n_ammo, n_kits)
    return at_least(ammo.name, n_ammo), at_least("repair-pack", n_kits), at_least("carbon", leg.fuel / 75 * 2), at_least("iron-ore", leg.oxidizer / 75 * 2), at_least("ice", (leg.fuel + leg.oxidizer) / 150)
  end
  local load = { at_least(task.item, task.count), supplies(out, out.ammo, out.kits) }
  local unload = { at_least(task.item, 0, "="), supplies(back, want_ammo, want_kits) }
  local here = pf.space_location and pf.space_location.name
  pf.schedule = { current = here == task.to and 2 or 1, records = { { station = task.from, wait_conditions = load }, { station = task.to, wait_conditions = unload } } }
  pf.paused = false
  local function short_of(item, n)
    if math.max(asked[item] or 0, pf.hub.get_item_count(item)) >= n then return "" end
    return string.format(". WARNING: it waits for %d %s, but the ship holds %d and hub_request asks for %d; raise the request or it may never leave", n, item, pf.hub.get_item_count(item), asked[item] or 0)
  end
  local ground, pad = game.planets[task.to].surface, false
  for _, e in pairs(ground and ground.find_entities_filtered { type = "cargo-landing-pad", force = c.force } or {}) do
    for _, sec in pairs(e.get_logistic_point()[1].sections) do
      for _, v in pairs(sec.filters) do if v.value and v.value.name == task.item and (v.min or 0) > 0 then pad = true end end
    end
  end
  finish(task, true, string.format("%s: %d %s from %s to %s, again and again. leaves %s with %d %s and %d repair packs, leaves %s with %d and %d; each time carbon %d, iron-ore %d, ice %d. request them with hub_request%s",
    pf.name, task.count, task.item, task.from, task.to, task.to, want_ammo, ammo.name, want_kits, task.from, out.ammo, out.kits,
    math.ceil(out.fuel / 75 * 2), math.ceil(out.oxidizer / 75 * 2), math.ceil((out.fuel + out.oxidizer) / 150),
    pad and "" or ". WARNING: no landing pad on " .. task.to .. " requests " .. task.item .. ", so it would never be unloaded; add pad_request")
    .. short_of(ammo.name, want_ammo) .. short_of("repair-pack", want_kits))
end

-- hub_untrash: {type="hub_untrash", platform}  捨てる欄に残った荷物を、本体の荷物の欄へ戻す
handlers.hub_untrash = function(c, task)
  local pf = platform_named(c, task.platform)
  if not pf or not pf.hub then return finish(task, false, "no space platform named " .. tostring(task.platform)) end
  local trash, main, moved = pf.hub.get_inventory(defines.inventory.hub_trash), pf.hub.get_inventory(defines.inventory.hub_main), {}
  for i = 1, #trash do
    local st = trash[i]
    if st.valid_for_read then
      local name, k = st.name, main.insert(st)
      if k > 0 then
        moved[#moved + 1] = name .. " " .. k
        st.count = st.count - k
      end
    end
  end
  local left = in_trash(pf)
  finish(task, not left, (#moved > 0 and "moved back " .. table.concat(moved, ", ") or "nothing moved") .. (left and "; no room for " .. left or ""))
end

-- halt: {type="halt", platform, off?}  飛んでいるプラットフォームの推進を止める。off=true で再開
handlers.halt = function(c, task)
  local pf = platform_named(c, task.platform)
  if not pf then return finish(task, false, "no space platform named " .. tostring(task.platform)) end
  pf.paused = not task.off
  finish(task, true, pf.name .. (pf.paused and " paused" or " resumed"))
end

-- land: {type="land", position?}  プラットフォームから、いま上にいる星へ降りる
handlers.land = function(c, task)
  if task.landing then
    if c.surface.planet and not c.cargo_pod then
      return finish(task, true, string.format("landed on %s at (%.1f, %.1f)", c.surface.name, c.position.x, c.position.y))
    end
    task.left = task.left - 1
    if task.left <= 0 then finish(task, false, "did not land") end
    return
  end
  local pf = c.surface.platform
  if not (pf and c.hub) then return finish(task, false, "not aboard a space platform") end
  if not pf.space_location then return finish(task, false, pf.name .. " is still flying") end
  local planet = game.planets[pf.space_location.name]
  if not planet then return finish(task, false, pf.space_location.name .. " has no ground to land on") end
  local ground = planet.surface or planet.create_surface()
  local pod = pf.hub.create_cargo_pod()
  if not pod then
    task.tries = (task.tries or 0) + 1
    if task.tries > 600 then finish(task, false, "no free hatch on the hub") end
    return
  end
  -- 本体に乗っているキャラは、そのままではポッドに移せない。写しを作って乗せ替える
  local n = c.clone { position = pod.position, surface = pf.surface }
  if n then pod.set_passenger(n) end
  if not n or not pod.get_passenger() then
    if n then n.destroy() end
    pod.destroy()
    return finish(task, false, "could not get into the pod")
  end
  c.destroy()
  storage.char = n
  pod.cargo_pod_destination = { type = defines.cargo_destination.surface, surface = ground, position = task.position and pos_of(task.position) or { 0, 0 } }
  task.landing, task.left = true, 7200
end

-- drop: {type="drop", platform, items={["steel-plate"]=400, ...}, overflow?}  本体の荷物を、いま上にいる星へ落とす。1 種類なら item, count でもよい。
-- 着陸パッドがあればそこへ、なければ (0, 0) のあたりに箱で残る。降りてくる間は、カメラを星の地面へ向ける
local FILM_NEAR, FILM_AFTER = 24, 90

handlers.drop = function(c, task)
  if task.pods then
    task.wait = task.wait - 1
    local flying = false
    for _, pod in pairs(task.pods) do
      if pod.valid then
        flying = true
        local d = pod.surface == task.ground and pod.cargo_pod_state == "descending" and pod.cargo_pod_destination
        if d and not storage.film then
          local at = d.position or (d.station and d.station.valid and d.station.position)
          at = at and (at.x or at[1]) and { x = at.x or at[1], y = at.y or at[2] } or { x = 0, y = 0 }
          if math.abs(pod.position.y - at.y) < FILM_NEAR then
            storage.film = { surface = task.ground, position = { x = pod.position.x, y = at.y } }
            task.film_from = game.tick
          end
        end
      end
    end
    if flying and task.wait > 0 then return end
    task.landed = task.landed or game.tick
    if not flying and task.film_from and game.tick - task.landed < FILM_AFTER then return end
    storage.film = nil
    if flying then return finish(task, false, "the pods did not arrive") end
    local n, at = 0, nil
    for _, e in pairs(task.ground.find_entities_filtered { name = "cargo-pod-container" }) do n, at = n + 1, at or e.position end
    return finish(task, true, string.format("dropped %s to %s in %d pods; %s%s", task.what, task.ground.name, #task.pods,
      at and string.format("%d pod containers on the ground, one at (%.0f, %.0f); empty them, they keep warning until then", n, at.x, at.y) or "no container on the ground",
      task.film_from and string.format(" [landing %d-%d]", task.film_from, game.tick) or ""))
  end
  local function so_far() return task.sent and string.format("; dropped %d items so far", task.sent) or "" end
  local pf = platform_named(c, task.platform)
  if not pf then return finish(task, false, "no space platform named " .. tostring(task.platform)) end
  if not pf.space_location then return finish(task, false, pf.name .. " is flying, not over a planet" .. so_far()) end
  local planet = game.planets[pf.space_location.name]
  if not planet then return finish(task, false, pf.space_location.name .. " has no ground to drop on") end
  local inv = pf.hub.get_inventory(defines.inventory.hub_main)
  if not task.sent then
    local left, what, bad = {}, {}, {}
    for name, n in pairs(task.items or { [task.item or ""] = task.count or 0 }) do
      if not prototypes.item[name] or n < 1 then return finish(task, false, "drop needs items and counts") end
      local have = inv.get_item_count(name)
      if have < n then bad[#bad + 1] = string.format("only %d %s", have, name) end
      left[name], what[#what + 1] = n, n .. " " .. name
    end
    if #what == 0 then return finish(task, false, "drop needs items and counts") end
    if #bad > 0 then return finish(task, false, table.concat(bad, ", ") .. " on " .. pf.name) end
    local pad = planet.surface and planet.surface.find_entities_filtered { type = "cargo-landing-pad", force = c.force, limit = 1 }[1]
    if pad and not task.overflow then
      local box, need = pad.get_inventory(defines.inventory.cargo_landing_pad_main), 0
      for name, n in pairs(left) do
        local size, room = prototypes.item[name].stack_size, 0
        for i = 1, #box do
          if box[i].valid_for_read and box[i].name == name then room = room + size - box[i].count end
        end
        need = need + math.ceil(math.max(0, n - room) / size)
      end
      local free = box.count_empty_stacks()
      if need > free then
        return finish(task, false, string.format("the landing pad has %d free slots but this needs %d; the rest would spill on the ground. Empty the pad, drop less, or add \"overflow\": true", free, need))
      end
    end
    task.ground, task.sent, task.out, task.left, task.what = planet.surface or planet.create_surface(), 0, {}, left, table.concat(what, ", ")
  end
  local pod = pf.hub.create_cargo_pod()
  if not pod then
    task.tries = (task.tries or 0) + 1
    if task.tries > 1800 then finish(task, false, "no free hatch on the hub" .. so_far()) end
    return
  end
  task.tries = 0
  local unit, loaded = pod.get_inventory(defines.inventory.cargo_unit), 0
  for name, n in pairs(task.left) do
    local want = math.min(n, inv.get_item_count(name))
    local k = want > 0 and unit.insert { name = name, count = want } or 0
    if k > 0 then
      inv.remove { name = name, count = k }
      task.left[name] = n > k and n - k or nil
      loaded = loaded + k
    end
  end
  if loaded == 0 then
    pod.destroy()
    return finish(task, false, "could not load the pod" .. so_far())
  end
  local pad = task.ground.find_entities_filtered { type = "cargo-landing-pad", force = c.force, limit = 1 }[1]
  pod.cargo_pod_destination = pad and { type = defines.cargo_destination.station, station = pad }
    or { type = defines.cargo_destination.surface, surface = task.ground, position = { 0, 0 } }
  task.sent = task.sent + loaded
  task.out[#task.out + 1] = pod
  if not next(task.left) then task.pods, task.wait, storage.film = task.out, 7200, nil end
end

-- 残った印を、材料があってロボットの届く分と、そうでない分に分ける。busy は、そこで働いているロボットがいるか
local function build_hopes(c, s, platform, area)
  local stock, robots, seen = {}, { all = 0, free = 0 }, {}
  local hopes, short, far, no_robots = 0, {}, 0, 0
  local hub = platform and platform.hub and platform.hub.valid and platform.hub.get_inventory(defines.inventory.hub_main)
  local me = not platform and c.surface == s and c.logistic_cell or nil
  local function look(pos, it)
    if platform then
      stock[it.name] = stock[it.name] or (hub and hub.get_item_count(it.name) or 0)
      if stock[it.name] >= it.count then hopes = hopes + 1 else short[it.name] = (short[it.name] or 0) + it.count end
      return
    end
    local nets = s.find_logistic_networks_by_construction_area(pos, c.force)
    if #nets == 0 then far = far + 1 return end
    local have, hands = 0, 0
    for _, net in pairs(nets) do
      if not seen[net.network_id] then
        seen[net.network_id] = true
        robots.all = robots.all + net.all_construction_robots
        robots.free = robots.free + net.available_construction_robots
      end
      hands = hands + net.all_construction_robots
      if it then have = have + net.get_item_count(it.name) end
    end
    if it and me and me.is_in_construction_range(pos) then have = have + c.get_item_count(it.name) end
    if it and have < it.count then short[it.name] = (short[it.name] or 0) + it.count
    elseif hands == 0 then no_robots = no_robots + 1
    else hopes = hopes + 1 end
  end
  local function first(proto) return proto.items_to_place_this and proto.items_to_place_this[1] or { name = proto.name, count = 1 } end
  for _, g in pairs(s.find_entities_filtered { name = platform and { "entity-ghost", "tile-ghost" } or "entity-ghost", force = c.force, position = area.position, radius = area.radius }) do
    look(g.position, first(g.ghost_prototype))
  end
  for _, e in pairs(s.find_entities_filtered { to_be_upgraded = true, force = c.force, position = area.position, radius = area.radius }) do
    look(e.position, first((e.get_upgrade_target())))
  end
  for _, e in pairs(s.find_entities_filtered { to_be_deconstructed = true, position = area.position, radius = area.radius }) do
    if platform then hopes = hopes + 1 else look(e.position) end
  end
  local why = {}
  for name, k in pairs(short) do why[#why + 1] = string.format("%s needs %d", name, k) end
  table.sort(why)
  local text = {}
  if #why > 0 then text[1] = "MISSING ITEMS here: " .. table.concat(why, ", ") end
  if far > 0 then text[#text + 1] = far .. " outside every roboport" end
  if no_robots > 0 then text[#text + 1] = no_robots .. " in a network with 0 construction robots" end
  return hopes, table.concat(text, "; "), robots.all > robots.free
end

-- 印が減らないまま、これだけ経ったら待つのをやめる（木材の置き場がない時など）
local BUILD_STALL = 1200

handlers.build_wait = function(c, task)
  task.left = (task.left or task.ticks or 3600) - 1
  if task.left > 0 and task.left % 30 ~= 0 then return end
  local at = task.position and { position = pos_of(task.position), radius = task.radius or 30 } or {}
  local s, platform = surface_of(c, task)
  platform = platform or s.platform
  local n = s.count_entities_filtered { name = task.on and { "entity-ghost", "tile-ghost" } or "entity-ghost", force = c.force, position = at.position, radius = at.radius }
    + s.count_entities_filtered { to_be_upgraded = true, force = c.force, position = at.position, radius = at.radius }
    + s.count_entities_filtered { to_be_deconstructed = true, position = at.position, radius = at.radius }
  if n == 0 then return finish(task, true, "all built") end
  if n ~= task.seen then task.seen, task.since = n, game.tick end
  local still = game.tick - task.since
  if task.left > 0 and still < 90 then return end
  local hopes, why, busy = build_hopes(c, s, platform, at)
  local see = " (see act.py " .. (platform and "platform)" or "ghosts)")
  if hopes == 0 and (not busy or still >= 600) then
    return finish(task, false, n .. " still not built, everything else is done. " .. why .. see)
  end
  if task.left <= 0 or still >= BUILD_STALL then
    finish(task, false, n .. " still not built" .. (task.left > 0 and ", no progress for " .. math.floor(still / 60) .. " s" or "") .. (why ~= "" and ". " .. why or "") .. see)
  end
end

-- request: {type="request", item, count, max_wait?}  物流ロボットに、手持ちが count 個になるまで運ばせる。count = 0 で注文をやめる
handlers.request = function(c, task)
  if not task.asked then
    if not prototypes.item[task.item or ""] then return finish(task, false, "unknown item " .. tostring(task.item)) end
    if not c.force.character_logistic_requests then return finish(task, false, "logistic requests are not researched yet") end
    local point = c.get_logistic_point(defines.logistic_member_index.character_requester)
    local sec = point.get_section(1) or point.add_section()
    local slot, free
    for i = 1, sec.filters_count + 1 do
      local v = i <= sec.filters_count and sec.get_slot(i).value
      if v and v.name == task.item then slot = i end
      if not v then free = free or i end
    end
    slot = slot or free
    if (task.count or 0) <= 0 then
      sec.clear_slot(slot)
      return finish(task, true, "request cleared: " .. task.item)
    end
    sec.set_slot(slot, { value = { type = "item", name = task.item, quality = "normal" }, min = task.count })
    task.asked = true
    task.left = task.max_wait and task.max_wait * 60 or 1800
  end
  task.left = task.left - 1
  local have = c.get_item_count(task.item)
  if have >= task.count then return finish(task, true, "delivered: " .. have .. " " .. task.item) end
  -- 網の外には届かないので、長く待たない
  if task.left > 120 and task.left % 60 == 0 and not c.surface.find_logistic_network_by_position(c.position, c.force) then task.left = 120 end
  if task.left <= 0 then
    local net = c.surface.find_logistic_network_by_position(c.position, c.force)
    -- 運んでいる途中なら、注文は残るので後で届く。ここで止めると、関係のない次の作業まで積まれない
    if net and net.get_item_count(task.item) > 0 and have + net.get_item_count(task.item) >= task.count then
      return finish(task, true, string.format("have %d of %d %s; the rest is still on its way (the network holds %d). check before you use it", have, task.count, task.item, net.get_item_count(task.item)))
    end
    finish(task, false, string.format("have %d of %d %s; %s", have, task.count, task.item,
      net and ("the network here holds " .. net.get_item_count(task.item) .. ", free logistic robots " .. net.available_logistic_robots)
      or "standing outside every logistic network"))
  end
end

-- 分配器の設定。filter: 絞り込む品（その品は priority の側の出口へ、ほかは反対側へ）。
-- priority: 出口の優先 "left"/"right"（filter だけなら "left"）。input_priority: 入口の優先。filter = "none" で外す
function set_splitter(e, task)
  if task.filter == "none" then
    e.splitter_filter = nil
  elseif task.filter then
    e.splitter_filter = { name = task.filter }
    if not task.priority then e.splitter_output_priority = "left" end
  end
  if task.priority then e.splitter_output_priority = task.priority end
  if task.input_priority then e.splitter_input_priority = task.input_priority end
end

-- splitter: {type="splitter", position, filter?, priority?, input_priority?}  置いてある分配器の設定を変える
handlers.splitter = function(c, task)
  local p = pos_of(task.position)
  local e = surface_of(c, task).find_entities_filtered { position = p, radius = 1, type = "splitter", force = c.force, limit = 1 }[1]
  if not e then return finish(task, false, "no splitter near " .. serpent.line(p)) end
  set_splitter(e, task)
  finish(task, true, string.format("splitter at %s: filter %s, output %s, input %s", serpent.line(e.position),
    e.splitter_filter and e.splitter_filter.name or "none", e.splitter_output_priority, e.splitter_input_priority))
end

-- filter: {type="filter", position, filter}  置いてある腕が扱う品を、filter（品の名前か一覧）だけにする。filter を省くと外す
handlers.filter = function(c, task)
  local e = find_target_entity(c, task)
  if not e then return finish(task, false, "no entity at " .. serpent.line(task.position)) end
  if e.filter_slot_count == 0 then return finish(task, false, e.name .. " has no filter slots") end
  local want = type(task.filter) == "table" and task.filter or { task.filter }
  if #want > e.filter_slot_count then return finish(task, false, string.format("%s has only %d filter slots", e.name, e.filter_slot_count)) end
  for _, n in ipairs(want) do
    if not prototypes.item[n] and not prototypes.asteroid_chunk[n] then return finish(task, false, "no item " .. tostring(n)) end
  end
  for i = 1, e.filter_slot_count do e.set_filter(i, want[i]) end
  if e.type == "inserter" then e.use_filters = #want > 0 end
  finish(task, true, string.format("%s at %s: %s", e.name, serpent.line(e.position), #want > 0 and "only " .. table.concat(want, ", ") or "no filter"))
end

-- 発電所の中は設備が詰まっていて、来た側から 8 マス手前の点には立てないことが多い。手の届く円の中の、道の通じる所へ歩く
local function reach_any_side(c, task, e)
  if c.can_reach_entity(e) then return true end
  if task.approached then
    finish(task, false, "out of reach: " .. e.name)
    return false
  end
  task.approached = true
  table.insert(storage.queue, 1, { type = "walk", position = { e.position.x, e.position.y }, radius = c.reach_distance - 2, unsafe = task.unsafe,
    fallback = { position = { e.position.x, e.position.y }, radius = 4 }, optional = task.optional })
  return false
end

-- wire: {type="wire", position, to={x,y}, name?, to_name?, color?="red", off?}  回路の線を 1 本つなぐ。off=true なら外す
handlers.wire = function(c, task)
  local a = find_target_entity(c, task)
  local b = find_target_entity(c, { position = task.to, name = task.to_name, on = task.on })
  if not a or not b then return finish(task, false, "no entity at " .. serpent.line(a and task.to or task.position)) end
  -- 設備に囲まれた電柱には近づけないことがあるので、どちらかの端に手が届けばよい
  if not task.on and not c.can_reach_entity(b) and not reach_any_side(c, task, a) then return end
  local id = defines.wire_connector_id[task.color == "green" and "circuit_green" or "circuit_red"]
  local ca, cb = a.get_wire_connector(id, true), b.get_wire_connector(id, true)
  if not ca or not cb then return finish(task, false, "no circuit connector on " .. (ca and b or a).name) end
  if task.off then
    ca.disconnect_from(cb)
    return finish(task, true, "wire removed")
  end
  if not ca.can_wire_reach(cb) then return finish(task, false, string.format("wire too long: %s to %s", serpent.line(a.position), serpent.line(b.position))) end
  if not ca.is_connected_to(cb) then ca.connect_to(cb, false) end
  for _, e in pairs { a, b } do
    if e.type == "space-platform-hub" then e.get_or_create_control_behavior().read_contents = true end
  end
  finish(task, true, string.format("wired %s to %s", a.name, b.name))
end

local function signal_of(k)
  if prototypes.virtual_signal["signal-" .. k] then return { type = "virtual", name = "signal-" .. k } end
  if prototypes.virtual_signal[k] then return { type = "virtual", name = k } end
  if prototypes.item[k] then return { type = "item", name = k } end
  if prototypes.fluid[k] then return { type = "fluid", name = k } end
end

-- condition: {type="condition", position, name?, signal="A"|品名|液体名, comparator?="<", constant}  回路の信号がこの条件の間だけ動かす。signal を省くと外す
--   蓄電池は {type="condition", position, output="A"}  残り（%）をその信号で流す
handlers.condition = function(c, task)
  local e = find_target_entity(c, task)
  if not e then return finish(task, false, "no entity at " .. serpent.line(task.position)) end
  if not task.on and not reach_any_side(c, task, e) then return end
  local want = task.signal or task.output
  local sig = want and signal_of(want)
  if want and not sig then return finish(task, false, "no signal, item or fluid named " .. tostring(want) .. "; nothing changed") end
  local cb = e.get_or_create_control_behavior()
  if e.type == "accumulator" then
    cb.read_charge = task.output ~= nil
    if task.output then cb.output_signal = sig end
    return finish(task, true, "accumulator outputs its charge as " .. tostring(task.output))
  end
  local ok = cb and pcall(function()
    cb.circuit_enable_disable = task.signal ~= nil
    if task.signal then
      cb.circuit_condition = { first_signal = sig, comparator = task.comparator or "<", constant = task.constant or 0 }
    end
  end)
  if not ok then return finish(task, false, e.name .. " cannot take a circuit condition") end
  finish(task, true, string.format("%s at %s: %s", e.name, serpent.line(e.position),
    task.signal and string.format("runs while %s %s %d", task.signal, task.comparator or "<", task.constant or 0) or "no condition"))
end

-- aim: {type="aim", position, targets, only?}  タレットが先に狙う敵・小惑星。only=true なら、ほかは撃たない。targets を [] にすると元に戻す
handlers.aim = function(c, task)
  local e = find_target_entity(c, task)
  if not e or not e.type:find("turret$") then return finish(task, false, "no turret at " .. serpent.line(task.position)) end
  local want = task.targets or {}
  for _, n in ipairs(want) do
    if not prototypes.entity[n] then return finish(task, false, "no entity " .. tostring(n)) end
  end
  for i = #e.priority_targets, 1, -1 do e.set_priority_target(i, nil) end
  for i, n in ipairs(want) do e.set_priority_target(i, n) end
  e.ignore_unprioritised_targets = #want > 0 and task.only == true
  finish(task, true, string.format("%s at %s aims at %s%s", e.name, serpent.line(e.position), #want > 0 and table.concat(want, ", ") or "anything",
    e.ignore_unprioritised_targets and " only" or ""))
end

-- set_bar: {type="set_bar", position, name?, slots}  箱の使える枠を slots 個に絞る（盗み箱の上限）。slots を省くと外す
handlers.set_bar = function(c, task)
  local e = find_target_entity(c, task)
  if not e then return finish(task, false, "no entity at " .. serpent.line(task.position)) end
  local inv = e.get_inventory(defines.inventory.chest)
  if not inv then return finish(task, false, e.name .. " has no chest inventory") end
  if task.slots then inv.set_bar(task.slots + 1) else inv.set_bar() end
  finish(task, true, string.format("%s at %s: %s", e.name, serpent.line(e.position),
    task.slots and ("limited to " .. task.slots .. " of " .. #inv .. " slots") or "no limit"))
end

-- tile: {type="tile", item="landfill", positions={{x,y},...}} か area={{x1,y1},{x2,y2}}  埋め立て材などのタイルを置く。
-- 届く所から置き、届く所がなくなったら次の所へ自分で歩く。埋め立て材は水の上だけ、ほかは水でない所だけに置く
handlers.tile = function(c, task)
  local s, platform = surface_of(c, task)
  local ip = prototypes.item[task.item or "landfill"]
  local res = ip and ip.place_as_tile_result
  if not res then return finish(task, false, "not a tile item: " .. tostring(task.item)) end
  if not task.todo then
    task.todo, task.laid = {}, 0
    if task.area then
      local a, b = pos_of(task.area[1]), pos_of(task.area[2])
      for x = math.floor(math.min(a.x, b.x)), math.floor(math.max(a.x, b.x)) do
        for y = math.floor(math.min(a.y, b.y)), math.floor(math.max(a.y, b.y)) do task.todo[#task.todo + 1] = { x = x, y = y } end
      end
    end
    for _, q in pairs(task.positions or {}) do local p = pos_of(q) task.todo[#task.todo + 1] = { x = math.floor(p.x), y = math.floor(p.y) } end
  end
  local want = res.result.name
  local is_fill = task.item == nil or task.item == "landfill"
  local function needs(t)
    local tile = s.get_tile(t.x, t.y)
    if tile.name == want then return false end
    local water = tile.prototype.collision_mask.layers["water_tile"] ~= nil
    return water == is_fill
  end
  if task.on then
    local n = 0
    for _, t in ipairs(task.todo) do
      if (platform or needs(t)) and s.get_tile(t.x, t.y).name ~= want and not s.find_entities_filtered { type = "tile-ghost", position = { t.x + 0.5, t.y + 0.5 }, limit = 1 }[1] then
        s.create_entity { name = "tile-ghost", inner_name = want, position = { t.x + 0.5, t.y + 0.5 }, force = c.force }
        n = n + 1
      end
    end
    return finish(task, true, "marked " .. n .. " " .. want)
  end
  local rest, put = {}, {}
  for _, t in ipairs(task.todo) do
    if needs(t) then
      if dist(c.position, { x = t.x + 0.5, y = t.y + 0.5 }) <= c.build_distance and #put < c.get_item_count(ip.name) then
        put[#put + 1] = { name = want, position = t }
      else
        rest[#rest + 1] = t
      end
    end
  end
  if #put > 0 then
    s.set_tiles(put, true)
    c.remove_item { name = ip.name, count = #put }
    task.laid = task.laid + #put
    task.stuck = nil
  end
  task.todo = rest
  if #rest == 0 then return finish(task, true, "laid " .. task.laid .. " " .. want) end
  if c.get_item_count(ip.name) < 1 then return finish(task, false, "out of " .. ip.name .. " after " .. task.laid .. ", " .. #rest .. " left") end
  if #put == 0 then
    if task.stuck then return finish(task, false, "cannot reach the next tile after " .. task.laid .. ", " .. #rest .. " left") end
    task.stuck = true
    -- 水の升へは歩けないので、いちばん近い升へ向かって、置ける距離の手前の点（陸か、埋めた所）まで歩く
    local t, td
    for _, q in ipairs(rest) do
      local d = dist(c.position, { x = q.x + 0.5, y = q.y + 0.5 })
      if not td or d < td then t, td = q, d end
    end
    local ap = approach_point(c, { x = t.x + 0.5, y = t.y + 0.5 }, math.max(1, c.build_distance - 2))
    table.insert(storage.queue, 1, { type = "walk", position = ap, radius = 1, unsafe = task.unsafe })
  end
end

-- station: {type="station", position, name}  列車の駅の名前を変える
handlers.station = function(c, task)
  local e = surface_of(c, task).find_entities_filtered { position = pos_of(task.position), radius = 2, type = "train-stop", force = c.force, limit = 1 }[1]
  if not e then return finish(task, false, "no train stop near " .. serpent.line(task.position)) end
  e.backer_name = task.name
  finish(task, true, "train stop at " .. serpent.line(e.position) .. " is now " .. task.name)
end

-- train: {type="train", position, schedule={{station="油田", wait={{type="full"},{type="time",ticks=5400,compare="or"}}}, ...}, manual=false}
-- 機関車のそばの列車の時刻表を決め、自動運転にする（manual=true で手動に戻す）。wait の type は full・empty・time・inactivity、
-- 液体や品の量で待つなら {type="fluid_count", fluid="crude-oil", count=10000}（item_count なら item=...、comparator 既定は ≥、count が 0 なら =）
handlers.train = function(c, task)
  local loco = surface_of(c, task).find_entities_filtered { position = pos_of(task.position), radius = 4, type = { "locomotive", "cargo-wagon", "fluid-wagon" }, force = c.force, limit = 1 }[1]
  if not loco then return finish(task, false, "no train near " .. serpent.line(task.position)) end
  local t = loco.train
  if task.schedule then
    local recs = {}
    for _, st in ipairs(task.schedule) do
      local w = {}
      for _, cond in ipairs(st.wait or { { type = "full" } }) do
        local wc = { type = cond.type, compare_type = cond.compare or "and", ticks = cond.ticks }
        if cond.fluid or cond.item then
          wc.condition = { first_signal = { type = cond.fluid and "fluid" or "item", name = cond.fluid or cond.item },
            comparator = cond.comparator or ((cond.count or 0) == 0 and "=" or "≥"), constant = cond.count or 0 }
        end
        w[#w + 1] = wc
      end
      recs[#recs + 1] = { station = st.station, wait_conditions = w }
    end
    t.schedule = { current = 1, records = recs }
  end
  if task.manual ~= nil then t.manual_mode = task.manual elseif task.schedule then t.manual_mode = false end
  task.checked = (task.checked or 0) + 1
  if task.checked < 3 then return end
  local sn = {}
  for k, v in pairs(defines.train_state) do sn[v] = k end
  local state = sn[t.state] or tostring(t.state)
  local ok = t.state ~= defines.train_state.no_path and t.state ~= defines.train_state.path_lost
  -- 燃料を入れ忘れた機関車は、自動にしても動かない（第 24 話）
  local dry = {}
  for _, l in pairs(t.locomotives.front_movers) do if l.get_fuel_inventory().is_empty() then dry[#dry + 1] = string.format("(%.0f, %.0f)", l.position.x, l.position.y) end end
  for _, l in pairs(t.locomotives.back_movers) do if l.get_fuel_inventory().is_empty() then dry[#dry + 1] = string.format("(%.0f, %.0f)", l.position.x, l.position.y) end end
  finish(task, ok, string.format("train %d: %s, %s%s%s", t.id, t.manual_mode and "manual" or "automatic", state,
    ok and "" or " (no path to the next station: check the rails and the station name)",
    #dry > 0 and ("; NO FUEL in the locomotive at " .. table.concat(dry, ", ") .. ": insert coal, or it will not move") or ""))
end

-- ride: {type="ride", station="油田", position?={x,y}, max_wait?=秒, wait_train?=秒}  駅で待っている列車まで歩いて乗り、その駅に着いたら降りる。
-- position を省くと、時刻表にその駅がある列車のうち、停まっている一番近い物に乗る。出発まで max_wait 秒（既定 60）を過ぎたら降りて FAIL。
-- 停まっている列車がなければ、走っている列車が次に停まる駅へ先に歩いて wait_train 秒待つ（既定は、近くを走っていれば 60、いなければ 0）
local function train_goes_to(t, name)
  local sc = t.schedule
  for _, r in ipairs(sc and sc.records or {}) do if r.station == name then return true end end
  return false
end

local function train_waits_for(t, name)
  return t.state == defines.train_state.wait_station and t.station and t.station.backer_name ~= name
end

-- 走っている列車 loco が次に停まる駅。行き先の駅へ向かっている時や、遠い時は、近くの乗り場を返す
local function boarding_stop(c, loco, name)
  local e = loco and loco.valid and loco.train.path_end_stop
  if e and e.backer_name ~= name and dist(e.position, c.position) <= 150 then return e end
  local best, bd
  for _, e in pairs(c.surface.find_entities_filtered { position = c.position, radius = 80, type = "train-stop", force = c.force }) do
    if e.connected_rail and e.backer_name ~= name then
      for _, t in pairs(e.get_train_stop_trains()) do
        if train_goes_to(t, name) then
          local d = dist(e.position, c.position)
          if not bd or d < bd then best, bd = e, d end
          break
        end
      end
    end
  end
  return best
end

handlers.ride = function(c, task)
  local name = task.station
  if not name then return finish(task, false, "ride needs a station name") end
  if task.loco and task.loco.valid and not task.boarded and not train_waits_for(task.loco.train, name) then
    task.missed = (task.missed or 0) + 1
    if task.missed >= 2 then return finish(task, false, "the train left before you got on, twice; walk instead") end
    task.want, task.loco, task.approached, task.waited = task.loco, nil, nil, 0
  end
  if not task.loco then
    local best, bd, moving, md
    if task.want and not task.want.valid then task.want = nil end
    local area = task.position and not task.want and { position = pos_of(task.position), radius = 8 } or { position = c.position, radius = 80 }
    for _, e in pairs(c.surface.find_entities_filtered { position = area.position, radius = area.radius, type = "locomotive", force = c.force }) do
      local mine = not (task.position and task.want) or e.train == task.want.train
      if mine and train_goes_to(e.train, name) and not e.train.manual_mode then
        if train_waits_for(e.train, name) then
          local d = dist(e.position, c.position)
          if not bd or d < bd then best, bd = e, d end
        else
          local d = dist(e.position, c.position)
          if not md or d < md then moving, md = e, d end
        end
      end
    end
    if not best then
      task.waited = (task.waited or 0) + 1
      task.want = task.want or moving
      if task.want or task.missed then task.near = true end
      if task.waited < (task.wait_train or (task.near and 60 or 0)) * 60 then
        local e = boarding_stop(c, task.want, name)
        if e and e.connected_rail and task.at_stop ~= e.unit_number then
          task.at_stop = e.unit_number
          -- 線路の上で待つと、入ってくる列車にひかれる
          local q = e.connected_rail.position
          local p = { x = e.position.x * 2 - q.x, y = e.position.y * 2 - q.y }
          if dist(p, c.position) > 3 then
            table.insert(storage.queue, 1, { type = "walk", position = p, radius = 2 })
          end
        end
        return
      end
      local where = {}
      for _, t in pairs(game.train_manager.get_trains { surface = c.surface }) do
        if train_goes_to(t, name) and t.front_stock then
          local p = t.front_stock.position
          where[#where + 1] = string.format("train %d %s (%.0f, %.0f)%s", t.id, t.station and "stopped at " .. t.station.backer_name or "moving near", p.x, p.y, t.manual_mode and " manual" or "")
        end
      end
      return finish(task, false, "no automatic train waiting to go to " .. name .. " within " .. area.radius .. " tiles; "
        .. (#where > 0 and table.concat(where, ", ") or "no train has that station") .. " (wait_train=seconds waits here)")
    end
    task.loco = best
    task.start_tick = game.tick
  end
  local loco = task.loco
  if not loco.valid then
    if c.vehicle then c.driving = false end
    return finish(task, false, "the train is gone")
  end
  local t = loco.train
  if c.vehicle ~= loco then
    if task.boarded then return finish(task, false, "left the train before " .. name) end
    if dist(c.position, loco.position) > 4 then
      if task.approached then return finish(task, false, "could not reach the train at " .. serpent.line(loco.position)) end
      task.approached = true
      table.insert(storage.queue, 1, { type = "walk", position = { x = loco.position.x, y = loco.position.y }, radius = 3 })
      return
    end
    if t.state ~= defines.train_state.wait_station and math.abs(t.speed) > 0.01 then
      return finish(task, false, "the train left before you got on")
    end
    if not pcall(function() loco.set_passenger(c) end) or c.vehicle ~= loco then loco.set_driver(c) end
    if c.vehicle ~= loco then return finish(task, false, "could not get on the train") end
    task.boarded, task.board_tick = true, game.tick
    log_line("got on train " .. t.id .. " to " .. name)
    return
  end
  local at = t.state == defines.train_state.wait_station and t.station
  if at and at.valid and at.backer_name == name and task.departed then
    c.driving = false
    return finish(task, true, string.format("rode train %d to %s: waited %.0f s to leave, %.0f s on the way; got off at (%.1f, %.1f) [boarded %d, left %d]",
      t.id, name, (task.departed - task.board_tick) / 60, (game.tick - task.departed) / 60, c.position.x, c.position.y, task.board_tick, task.departed))
  end
  if not task.departed then
    if math.abs(t.speed) > 0.01 then
      task.departed = game.tick
    elseif game.tick - task.board_tick > (task.max_wait or 60) * 60 then
      c.driving = false
      return finish(task, false, string.format("the train did not leave within %d s; got off [boarded %d, left %d]", task.max_wait or 60, task.board_tick, game.tick))
    end
  elseif game.tick - task.departed > 36000 then
    c.driving = false
    return finish(task, false, "did not arrive at " .. name .. " within 10 min; got off")
  end
end

-- rail_line: {type="rail_line", position, direction="north"|"east", length}  まっすぐの線路を敷く。
-- straight-rail は 2 マスずつ置く。曲がりは place で curved-rail-a / curved-rail-b を置く
handlers.rail_line = function(c, task)
  task.done_n = task.done_n or 0
  local n = math.ceil((task.length or 2) / 2)
  if task.done_n >= n then return finish(task, true, "laid " .. n .. " straight rails") end
  local p0 = pos_of(task.position)
  local d = task.direction == "east" and { 2, 0 } or { 0, -2 }
  if task.direction == "south" then d = { 0, 2 } elseif task.direction == "west" then d = { -2, 0 } end
  local p = { x = p0.x + d[1] * task.done_n, y = p0.y + d[2] * task.done_n }
  local dir = (d[1] ~= 0) and "east" or "north"
  local ex = c.surface.find_entities_filtered { position = p, radius = 0.5, type = "straight-rail", limit = 1 }[1]
  if ex then task.done_n = task.done_n + 1 return end
  table.insert(storage.queue, 1, { type = "place", name = "rail", position = p, direction = dir, unsafe = task.unsafe })
  task.done_n = task.done_n + 1
end

-- 離れた所から、弾と燃料をロボットに運んでもらう印を付ける
local function ask_insert(c, task, e)
  local item = prototypes.item[task.item or ""]
  if not item then return finish(task, false, "no item " .. tostring(task.item)) end
  if e.type == "entity-ghost" then
    -- 建つ前の印にも頼める。建ったすぐ後に、ロボットが入れる
    local proto = e.ghost_prototype
    local inv = item.type == "ammo" and proto.type == "ammo-turret" and defines.inventory.turret_ammo
      or item.fuel_value > 0 and proto.burner_prototype and defines.inventory.fuel
    if not inv then return finish(task, false, "robots cannot bring " .. task.item .. " to " .. e.ghost_name) end
    local n, plan = math.min(task.count or item.stack_size, item.stack_size), {}
    for _, p in pairs(e.insert_plan) do if p.id.name ~= task.item then plan[#plan + 1] = p end end
    plan[#plan + 1] = { id = { name = task.item, quality = "normal" }, items = { in_inventory = { { inventory = inv, stack = 0, count = n } } } }
    e.insert_plan = plan
    return finish(task, true, string.format("robots will bring %d %s once %s is built", n, task.item, e.ghost_name) .. beyond_robots(c, task, e.position))
  end
  local inv = item.type == "ammo" and e.type == "ammo-turret" and e.get_inventory(defines.inventory.turret_ammo) or item.fuel_value > 0 and e.get_fuel_inventory()
  if not inv then return finish(task, false, "from far away robots can only bring ammo to turrets and fuel to burners, not " .. task.item .. " to " .. e.name) end
  local left, slots = task.count or item.stack_size, {}
  for i = 1, #inv do
    local st = inv[i]
    local room = st.valid_for_read and (st.name == task.item and item.stack_size - st.count or 0) or item.stack_size
    local n = math.min(left, room)
    if n > 0 then
      slots[#slots + 1] = { inventory = inv.index, stack = i - 1, count = n }
      left = left - n
    end
  end
  if #slots == 0 then return finish(task, false, "no room for " .. task.item .. " in " .. e.name) end
  local plan, removal = { { id = { name = task.item, quality = "normal" }, items = { in_inventory = slots } } }, {}
  local old = e.item_request_proxy
  if old then
    for _, p in pairs(old.insert_plan) do if p.id.name ~= task.item then plan[#plan + 1] = p end end
    removal = old.removal_plan
    old.destroy()
  end
  local x = e.surface.create_entity { name = "item-request-proxy", position = e.position, force = c.force, target = e, modules = plan, removal_plan = removal }
  finish(task, x ~= nil, string.format("robots will bring %d %s to %s", (task.count or item.stack_size) - left, task.item, e.name) .. beyond_robots(c, task, e.position))
end

-- insert: {type="insert", position, name?(entity), item, count}
-- 作った物が箱でなく、ベルト・次の機械・管へ流れていく機械か
local function feeds_line(e)
  local r = e.get_recipe()
  if not r or e.products_finished == 0 then return end
  for _, p in pairs(r.products) do if p.type == "fluid" then return "pipe" end end
  for _, i in pairs(e.surface.find_entities_filtered { type = "inserter", position = e.position, radius = 5, force = e.force }) do
    local to = i.pickup_target == e and i.drop_target
    if to and to.type ~= "container" and to.type ~= "logistic-container" then return to.name end
  end
end

-- recipe: {type="recipe", position={x,y}, recipe=...}  手の届く組立機のレシピを決める。流れている線の機械なら、替えた上で知らせる
handlers.recipe = function(c, task)
  local e = surface_of(c, task).find_entities_filtered { position = pos_of(task.position), radius = 0.8, type = "assembling-machine", limit = 1 }[1]
  if not e then return finish(task, false, "no assembling machine at " .. serpent.line(task.position)) end
  if not task.on and not reach_or_walk(c, task, e) then return end
  local r = prototypes.recipe[task.recipe or ""]
  if not r then return finish(task, false, "no recipe " .. tostring(task.recipe)) end
  if not c.force.recipes[task.recipe].enabled then return finish(task, false, "recipe " .. task.recipe .. " is not researched") end
  -- 作れないレシピを渡しても、set_recipe は黙って何もしない
  local can = false
  for _, k in pairs(r.categories) do can = can or e.prototype.crafting_categories[k] end
  if not can then return finish(task, false, e.name .. " cannot make " .. task.recipe) end
  local now = e.get_recipe()
  local to = now and now.name ~= task.recipe and feeds_line(e)
  local was = now and now.name
  -- 借りた機械を元のレシピへ戻す時は知らせない
  storage.lent = storage.lent or {}
  if storage.lent[e.unit_number] == task.recipe then
    storage.lent[e.unit_number], to = nil, nil
  elseif to then
    storage.lent[e.unit_number] = storage.lent[e.unit_number] or was
  end
  local back = change_recipe(c, e, task.recipe)
  finish(task, true, "recipe " .. task.recipe .. (back and "; got back " .. back or "") .. (to and string.format("; WARNING: this %s was feeding a line (%s -> %s), which now starves. Better to build a separate machine for %s; if you keep this, switch it back soon", e.name, was, to, task.recipe) or ""))
end

-- ロケット 1 機に積める重さ（1 トン。単位は g）
local ROCKET_LIFT = 1000000
local PART_ITEMS = { ["processing-unit"] = true, ["low-density-structure"] = true, ["rocket-fuel"] = true, ["space-platform-starter-pack"] = true }

-- 発射台へ入れる物が荷物なら、完成したロケットの荷室へ入れる。部品の材料は、cargo = true の時だけ荷物とみなす。
-- LuaEntity.insert だと荷室の手前の枠に入り、積まずに飛ぶ
-- ロケットが立つまで until_ready の tick だけ待つ。待っている間は true
local function rocket_coming(e, task)
  if e.rocket_silo_status == defines.rocket_silo_status.rocket_ready then return false end
  task.give_up = task.give_up or game.tick + (task.until_ready or 0)
  return game.tick < task.give_up
end

local function load_rocket(c, e, task, n)
  if rocket_coming(e, task) then return end
  if e.rocket_silo_status ~= defines.rocket_silo_status.rocket_ready then
    return finish(task, false, "rocket is not ready (parts " .. e.rocket_parts .. ")")
  end
  local hold = e.get_inventory(defines.inventory.rocket_silo_attached_cargo_unit)
  local loaded = 0
  for _, it in pairs(hold.get_contents()) do loaded = loaded + it.count * prototypes.item[it.name].weight end
  local fit = math.min(n, math.floor((ROCKET_LIFT - loaded) / prototypes.item[task.item].weight))
  local put = fit > 0 and hold.insert { name = task.item, count = fit } or 0
  local free = hold.count_empty_stacks()
  if put > 0 then c.remove_item { name = task.item, count = put } end
  loaded = loaded + put * prototypes.item[task.item].weight
  finish(task, put > 0, string.format("loaded %d %s into the rocket (%.0f/1000 kg, %d of %d slots free)", put, task.item, loaded / 1000, free, #hold))
end

local FED = { furnace = true, boiler = true, ["mining-drill"] = true, ["assembling-machine"] = true }
local BELTS = { ["transport-belt"] = true, ["underground-belt"] = true, splitter = true }

local function has_fuel(src, steps)
  if BELTS[src.type] then
    for i = 1, src.get_max_transport_line_index() do
      for _, st in pairs(src.get_transport_line(i).get_contents()) do
        if prototypes.item[st.name].fuel_value > 0 then return true end
      end
    end
    -- まばらに流れる石炭を見落とさないよう、少し上流まで見る。分配器はフィルターで石炭を止めることがあるので越えない
    local up = src.type == "transport-belt" and steps > 0 and src.belt_neighbours.inputs or {}
    for _, b in pairs(up) do
      if b.type ~= "splitter" and has_fuel(b, steps - 1) then return true end
    end
    return false
  end
  local inv = src.burner and src.burner.inventory or src.get_output_inventory()
  for _, st in pairs(inv and inv.get_contents() or {}) do
    if prototypes.item[st.name].fuel_value > 0 then return true end
  end
  return false
end

local function fuel_arrives(e)
  for _, i in pairs(e.surface.find_entities_filtered { type = "inserter", position = e.position, radius = 5, force = e.force }) do
    if i.drop_target == e and i.pickup_target and has_fuel(i.pickup_target, 10) then return true end
  end
  return false
end

handlers.insert = function(c, task)
  local e = find_target_entity(c, task)
  if not e then return finish(task, false, "no entity at " .. serpent.line(task.position)) end
  -- 石炭の来ない炉に、話をまたいで手で足し続けていた（第 67・72 話）
  local by_hand = FED[e.type] and e.burner and prototypes.item[task.item or ""] and prototypes.item[task.item].fuel_value > 0 and not fuel_arrives(e)
  -- 序盤は手で燃料を入れるのが普通なので、電気炉を作れるようになるまでは止めない
  if by_hand and type(task.why) ~= "string" and c.force.recipes["electric-furnace"].enabled then
    return finish(task, false, "no fuel reaches " .. e.name .. " by itself, so it will run out again; bring fuel by belt and inserter, use an electric one, or remove it (to insert anyway, say why: \"why\":\"...\")")
  end
  if task.on then return ask_insert(c, task, e) end
  if not reach_or_walk(c, task, e) then return end
  local have = c.get_item_count(task.item)
  local n = math.min(have, task.count or have)
  if n <= 0 then return finish(task, false, "no " .. task.item) end
  if e.type == "rocket-silo" and (task.cargo or not PART_ITEMS[task.item]) then return load_rocket(c, e, task, n) end
  local place = prototypes.item[task.item].place_result
  local inserted
  if place then
    inserted = hand_over(c.get_main_inventory(), e, task.item, n)
  elseif prototypes.item[task.item].equipment_grid and e.get_output_inventory() then
    inserted = move_fitted(c.get_main_inventory(), e.get_output_inventory(), task.item, n)
  else
    inserted = e.insert { name = task.item, count = n }
    if inserted > 0 then c.remove_item { name = task.item, count = inserted } end
  end
  finish(task, inserted > 0, "inserted " .. inserted .. " " .. task.item .. " into " .. e.name
    .. (task.count and inserted < task.count and " (asked " .. task.count .. ")" or "")
    .. (inserted == 0 and e.type == "rocket-silo" and e.use_transitional_requests and "; automatic requests are on, turn them off first with silo_auto (\"off\": true)" or "")
    .. (by_hand and "; no fuel reaches it by itself, so it will run out again" or ""))
end

-- take: {type="take", position, name?, item?, from="input"?}  出力スロット（なければ全体）から回収。from = "input" で組立機・かまど・研究所の材料の側から
local BELT_TYPES = { ["transport-belt"] = true, ["underground-belt"] = true, splitter = true }

handlers.take = function(c, task)
  -- 取る物を name に書いた時は item と読む。craft の recipe、place の name と取り違えやすい（第 31 話）
  if not task.item and task.name and prototypes.item[task.name] and not (prototypes.entity[task.name]
    and c.surface.find_entities_filtered { name = task.name, position = pos_of(task.position), radius = 1, limit = 1 }[1]) then
    task.item, task.name = task.name, nil
  end
  local e = find_target_entity(c, task)
  if not e then return finish(task, false, "no entity at " .. serpent.line(task.position)) end
  if not reach_or_walk(c, task, e) then return end
  if BELT_TYPES[e.type] then
    -- ベルトの上の物を拾う。count を付けるとその数まで
    local left, got = task.count or math.huge, 0
    for i = 1, e.get_max_transport_line_index() do
      local line = e.get_transport_line(i)
      for _, st in pairs(line.get_contents()) do
        if left <= 0 then break end
        if not task.item or st.name == task.item then
          local n = c.insert { name = st.name, count = math.min(st.count, left), quality = st.quality }
          if n > 0 then
            line.remove_item { name = st.name, count = n, quality = st.quality }
            left, got = left - n, got + n
          end
        end
      end
    end
    return finish(task, true, "took " .. got .. " from belt")
  end
  local inv
  if task.from == "input" then
    inv = e.get_inventory(e.type == "lab" and defines.inventory.lab_input or defines.inventory.crafter_input)
    if not inv then return finish(task, false, e.name .. " has no input inventory") end
  end
  -- 発射台からは、ロケットに積んだ荷物を降ろす
  if e.type == "rocket-silo" and e.rocket_silo_status == defines.rocket_silo_status.rocket_ready then
    inv = e.get_inventory(defines.inventory.rocket_silo_attached_cargo_unit)
  end
  inv = inv or e.type == "character-corpse" and e.get_inventory(defines.inventory.character_corpse) or e.get_output_inventory()
  if not inv then return finish(task, false, "no output inventory") end
  local moved = {}
  -- count を付けると、その数まで取る（第 19 話で、200 個のつもりが箱の 946 個を全部取った）
  local left = task.count or math.huge
  for _, st in pairs(inv.get_contents()) do
    if left <= 0 then break end
    if not task.item or st.name == task.item then
      local want, n = math.min(st.count, left), nil
      if prototypes.item[st.name].place_result then
        n = hand_over(inv, c, st.name, want, st.quality)
      elseif prototypes.item[st.name].equipment_grid then
        n = move_fitted(inv, c.get_main_inventory(), st.name, want)
      else
        n = c.insert { name = st.name, count = want, quality = st.quality }
        if n > 0 then inv.remove { name = st.name, count = n, quality = st.quality } end
      end
      left = left - n
      if n > 0 then
        moved[#moved + 1] = n .. " " .. st.name
      end
    end
  end
  -- 品を名指しして 0 個だった時を ok にすると、取れたつもりで話してしまう（第 51 話）
  local miss = #moved == 0 and task.item and not task.optional
  finish(task, not miss, "took " .. (#moved > 0 and table.concat(moved, ", ") or "nothing")
    .. (miss and " (" .. (c.can_insert { name = task.item } and "no " .. task.item .. " there; for materials waiting to be used add \"from\": \"input\"" or "inventory full") .. ")" or ""))
end

-- 荷物を全部入れるのに要る枠の数と、今の空き枠。同じ品の積みかけの枠に入る分は数えない
local function slots_needed(cargo, inv)
  local need, room = 0, {}
  for i = 1, #inv do
    local st = inv[i]
    if st.valid_for_read then room[st.name] = (room[st.name] or 0) + st.prototype.stack_size - st.count end
  end
  for _, it in pairs(cargo.get_contents()) do
    need = need + math.ceil(math.max(0, it.count - (room[it.name] or 0)) / prototypes.item[it.name].stack_size)
  end
  return need, inv.count_empty_stacks()
end

-- silo_auto: {type="silo_auto", position, off?}  発射台が船の注文を自動で積む設定を入れる。入っている間は、腕でスターターパックを積めない
handlers.silo_auto = function(c, task)
  local e = surface_of(c, task).find_entities_filtered { position = pos_of(task.position), radius = 5, type = "rocket-silo", force = c.force, limit = 1 }[1]
  if not e then return finish(task, false, "no rocket silo at " .. serpent.line(task.position)) end
  if not task.on and not reach_or_walk(c, task, e) then return end
  e.use_transitional_requests = not task.off
  finish(task, true, task.off and "automatic requests off; inserters can load a starter pack now" or "automatic requests on")
end

-- launch: {type="launch", position, platform="名前", overflow?}  スターターパックを積んだロケットで、新しい宇宙プラットフォームを作りに行く。
-- プラットフォームを作ると、パックを積んだ発射台が次の tick に自分で打ち上げる。
-- 同じ名前のプラットフォームがもうあれば、ロケットの荷物をその本体へ届ける。本体に入りきらない時は overflow を付けないと打ち上げない
handlers.launch = function(c, task)
  if task.made then
    if task.made.state == defines.space_platform_state.starter_pack_on_the_way then
      return finish(task, true, "launched to space platform " .. task.made.name)
    end
    task.left = task.left - 1
    if task.left <= 0 then
      task.made.destroy(0)
      finish(task, false, "the silo did not launch; the platform was removed")
    end
    return
  end
  local s = surface_of(c, task)
  local e = s.find_entities_filtered { position = pos_of(task.position), radius = 5, type = "rocket-silo", force = c.force, limit = 1 }[1]
  if not e then return finish(task, false, "no rocket silo at " .. serpent.line(task.position)) end
  if not task.on and not reach_or_walk(c, task, e) then return end
  if rocket_coming(e, task) then return end
  if e.rocket_silo_status ~= defines.rocket_silo_status.rocket_ready then
    return finish(task, false, "rocket is not ready (parts " .. e.rocket_parts .. ")")
  end
  for _, pf in pairs(c.force.platforms) do
    if pf.valid and pf.name == task.platform and pf.hub then
      if not pf.space_location or pf.space_location.name ~= s.planet.name then
        return finish(task, false, pf.name .. " is not in orbit here")
      end
      local load = {}
      for _, it in pairs(e.get_inventory(defines.inventory.rocket_silo_attached_cargo_unit).get_contents()) do load[#load + 1] = it.count .. " " .. it.name end
      if #load == 0 then return finish(task, false, "the rocket is empty; insert cargo into the silo first") end
      local need, free = slots_needed(e.get_inventory(defines.inventory.rocket_silo_attached_cargo_unit), pf.hub.get_inventory(defines.inventory.hub_main))
      if need > free and not task.overflow then
        return finish(task, false, string.format("%s has %d free slots but this cargo needs %d; the rest would spill. Free some slots, take cargo back out of the silo, or add \"overflow\": true",
          pf.name, free, need))
      end
      -- 2 つ目の引数のキャラは乗客になり、宇宙へ運ばれる
      local ok = e.launch_rocket { type = defines.cargo_destination.station, station = pf.hub }
      return finish(task, ok, (ok and "launched " or "launch failed: ") .. table.concat(load, ", ") .. " to " .. pf.name)
    end
  end
  local pack = "space-platform-starter-pack"
  if e.get_inventory(defines.inventory.rocket_silo_rocket).get_item_count(pack) == 0 then
    return finish(task, false, "insert " .. pack .. " into the silo first")
  end
  task.made = c.force.create_space_platform { name = task.platform, planet = s.planet.name, starter_pack = pack }
  task.left = 120
  if not task.made then finish(task, false, "cannot create a space platform") end
end

-- wait: {type="wait", ticks=n}
handlers.wait = function(c, task)
  task.left = (task.left or task.ticks or 60) - 1
  if task.left <= 0 then finish(task, true) end
end

-- shoot: {type="shoot", radius=20, position={x,y}?, ticks=1800?}
-- 半径の中の敵がいなくなるまで撃つ。position を付けるとその場所に一番近い敵（巣も含む）を狙う。
-- 弾倉は撃ち尽くすまで個数が減らないので、残りの弾数で数える
local function rounds(inv)
  local n = 0
  for i = 1, #inv do
    local st = inv[i]
    if st.valid_for_read then n = n + (st.count - 1) * st.prototype.magazine_size + st.ammo end
  end
  return n
end
handlers.shoot = function(c, task)
  local ammo = c.get_inventory(defines.inventory.character_ammo)
  if not task.ammo0 then
    -- 銃のない時に拾った弾倉は持ち物の欄に入ったままになるので、弾の欄へ移す
    local main = c.get_main_inventory()
    for i = 1, #main do
      local st = main[i]
      local room = 20 - ammo.get_item_count()
      if st.valid_for_read and st.type == "ammo" and room > 0 then
        local moved = ammo.insert { name = st.name, count = math.min(st.count, room), quality = st.quality }
        if moved > 0 then st.count = st.count - moved end
      end
    end
    task.ammo0 = rounds(ammo) task.left = task.ticks or 1800
  end
  task.left = task.left - 1
  local center = task.position and pos_of(task.position) or c.position
  local target = c.surface.find_nearest_enemy { position = center, max_distance = task.radius or 20, force = c.force }
  local function done(ok, msg)
    c.shooting_state = { state = defines.shooting.not_shooting }
    finish(task, ok, msg .. "; fired " .. (task.ammo0 - rounds(ammo)) .. " rounds, " .. ammo.get_item_count() .. " magazines left")
  end
  if not target then return done(true, "no enemies left") end
  if ammo.is_empty() then return done(false, "out of ammo, enemies remain at " .. serpent.line(target.position)) end
  if task.left <= 0 then return done(false, "time up, enemies remain at " .. serpent.line(target.position)) end
  c.shooting_state = { state = defines.shooting.shooting_enemies, position = target.position }
end

-- 車と戦車 -----------------------------------------------------------

local CAR_HALF = 1.15
local CAR_SPEED = 0.25
local CAR_WEAK = 0.4
local STRUCTURES = { "unit-spawner", "turret" }

local function car_near(c)
  local best, bd
  for _, e in pairs(c.surface.find_entities_filtered { type = "car", force = c.force, position = c.position, radius = 20 }) do
    local d = dist(e.position, c.position)
    if not e.get_driver() and (not bd or d < bd) then best, bd = e, d end
  end
  return best, bd
end

-- 乗っている車を返す。まだなら、近くの車まで歩いて乗る
local function in_car(c, task)
  local v = car_of(c)
  if v then task.boarded = true return v end
  if task.boarded then
    finish(task, false, "the vehicle was destroyed; you are on foot at " .. serpent.line(c.position))
    return
  end
  local e, d = car_near(c)
  if not e then
    finish(task, false, "no car or tank within 20 tiles; place one, then insert fuel and ammo")
    return
  end
  if d > 5 then
    if task.approached then finish(task, false, "could not reach the " .. e.name) return end
    task.approached = true
    table.insert(storage.queue, 1, { type = "walk", position = { x = e.position.x, y = e.position.y }, radius = 4 })
    return
  end
  e.set_driver(c)
end

local function ask_car_path(c, car, task, goal, radius)
  local s, from = c.surface, car.position
  local steps, missing = math.ceil(dist(from, goal) / 32), false
  for i = 0, steps do
    local p = { x = from.x + (goal.x - from.x) * i / math.max(steps, 1), y = from.y + (goal.y - from.y) * i / math.max(steps, 1) }
    if not s.is_chunk_generated { math.floor(p.x / 32), math.floor(p.y / 32) } then
      s.request_to_generate_chunks(p, 1)
      missing = true
    end
  end
  if missing then s.force_generate_chunk_requests() end
  task.path, task.wp, task.path_failed = nil, nil, nil
  task.asked = game.tick
  task.path_id = s.request_path {
    bounding_box = { { -CAR_HALF, -CAR_HALF }, { CAR_HALF, CAR_HALF } },
    collision_mask = car.prototype.collision_mask,
    start = from, goal = goal, force = c.force, radius = radius, entity_to_ignore = car,
    can_open_gates = true,
    pathfind_flags = { cache = false, prefer_straight_paths = true },
  }
  -- 車はベルトに乗って速くならない
  task.fine = true
  storage.path_waiting = storage.path_waiting or {}
  storage.path_waiting[task.path_id] = task
end

local RIDE = defines.riding

local function halt_car(c, car)
  c.riding_state = { acceleration = math.abs(car.speed) > 0.005 and RIDE.acceleration.braking or RIDE.acceleration.nothing, direction = RIDE.direction.straight }
  return math.abs(car.speed) <= 0.005
end

local function steer_car(c, car, to, limit)
  local dx, dy = to.x - car.position.x, to.y - car.position.y
  local want = (math.atan2(dy, dx) / (2 * math.pi) + 0.25) % 1
  local off = (want - car.orientation + 0.5) % 1 - 0.5
  local turn = math.abs(off) < 0.01 and RIDE.direction.straight or off > 0 and RIDE.direction.right or RIDE.direction.left
  local cap = math.abs(off) > 0.1 and 0 or math.abs(off) > 0.04 and math.min(limit, 0.1) or limit
  local go = car.speed < cap and RIDE.acceleration.accelerating or car.speed > cap + 0.03 and RIDE.acceleration.braking or RIDE.acceleration.nothing
  -- 曲がる時に車体の角が木や建物に当たると、位置も向きも変わらなくなる。前後に揺すって抜ける
  local w = storage.car_watch
  if not w or w.id ~= car.unit_number or dist(w, car.position) > 0.3 or math.abs(w.o - car.orientation) > 0.01 or game.tick - w.seen > 5 then
    w = { id = car.unit_number, x = car.position.x, y = car.position.y, o = car.orientation, since = game.tick, push = w and w.push }
    storage.car_watch = w
  end
  w.seen = game.tick
  if (limit > 0 or turn ~= RIDE.direction.straight) and game.tick - w.since > 40 then
    if (game.tick - w.since) % 40 == 1 then w.push = not w.push end
    go, turn = w.push and RIDE.acceleration.reversing or RIDE.acceleration.accelerating, RIDE.direction.straight
  end
  c.riding_state = { acceleration = go, direction = turn }
end

-- goal まで走る。着いたら "there"、行けないと訳を返す
local function drive_to(c, car, task, goal, radius)
  if dist(car.position, goal) <= radius then
    if halt_car(c, car) then return "there" end
    return
  end
  if not task.asked then ask_car_path(c, car, task, goal, radius) return end
  if task.path_failed then
    halt_car(c, car)
    task.wider = (task.wider or radius) * 2
    if task.wider > 48 or task.wider >= dist(car.position, goal) then
      -- 車体が建物や木に触れていると、道探しは始めの一歩から失敗する
      task.nudged = (task.nudged or 0) + 1
      if task.nudged > 3 then return "no way through for the vehicle" end
      task.stuck, task.wider, task.path_failed, task.path = task.nudged, nil, nil, {}
      task.backing = game.tick + 40
      return
    end
    ask_car_path(c, car, task, goal, task.wider)
    return
  end
  if not task.path then halt_car(c, car) return end
  if task.backing then
    c.riding_state = { acceleration = RIDE.acceleration.reversing, direction = (task.stuck or 0) % 2 == 0 and RIDE.direction.left or RIDE.direction.right }
    if game.tick >= task.backing then
      task.backing = nil
      ask_car_path(c, car, task, goal, task.wider or radius)
    end
    return
  end
  task.wp = task.wp or 1
  while task.path[task.wp] and dist(car.position, task.path[task.wp].position) < 2.5 do task.wp = task.wp + 1 end
  local wp = task.path[task.wp]
  if not wp then
    if not halt_car(c, car) then return end
    return dist(car.position, goal) <= radius + 3 and "there" or string.format("blocked %.0f tiles short", dist(car.position, goal))
  end
  steer_car(c, car, wp.position, math.min(task.speed or CAR_SPEED, 0.05 + dist(car.position, task.path[#task.path].position) * 0.02))
  if game.tick % 90 == 0 then
    local p = car.position
    if task.last_pos and dist(task.last_pos, p) < 0.5 and math.abs((task.last_turn or 0) - car.orientation) < 0.02 then
      task.stuck = (task.stuck or 0) + 1
      if task.stuck > 6 then return "stuck at " .. serpent.line(p) end
      task.backing, task.last_pos = game.tick + 50, nil
      return
    end
    task.last_pos, task.last_turn = { x = p.x, y = p.y }, car.orientation
  end
end

-- 来た道を戻る。道を探し直すと、木に触れた所からは見つからない。酸の付いた戦車は、後ろ向きには進めない
local function follow_back(c, car, trail, limit)
  while #trail > 1 and dist(car.position, trail[#trail]) < 2.5 do trail[#trail] = nil end
  local to = trail[#trail]
  if #trail == 1 and dist(car.position, to) < 5 then return halt_car(c, car) and "there" or nil end
  steer_car(c, car, to, limit or CAR_SPEED)
end

-- 銃の番号・射程・弾があるか
local function car_guns(car)
  local ammo, out = car.get_inventory(defines.inventory.car_ammo), {}
  for i, g in pairs(car.prototype.indexed_guns or {}) do
    if ammo and ammo[i] and ammo[i].valid_for_read then out[g.name] = { index = i, range = g.attack_parameters.range, ammo = ammo[i].name } end
  end
  return out
end

local function fire_at(c, car, gun, target)
  if not gun or not target then
    c.shooting_state = { state = defines.shooting.not_shooting }
    return
  end
  if car.selected_gun_index ~= gun.index then car.selected_gun_index = gun.index end
  c.shooting_state = { state = defines.shooting.shooting_enemies, position = target.position }
end

local function closest(list, p)
  local best, bd
  for _, e in pairs(list) do
    local d = dist(e.position, p)
    if not bd or d < bd then best, bd = e, d end
  end
  return best, bd
end

-- 走りながら、近くの虫を機関銃で撃つ
local function fend_off(c, car)
  local guns = car_guns(car)
  local mg = guns["tank-machine-gun"] or guns["vehicle-machine-gun"]
  local u = mg and car.surface.find_nearest_enemy { position = car.position, max_distance = mg.range, force = c.force }
  fire_at(c, car, mg, u)
  return u
end

local function car_health(car)
  return string.format("%s health %d/%d", car.name, car.health, car.max_health)
end

local function car_load(car)
  local n = {}
  for _, i in pairs(car.get_inventory(defines.inventory.car_ammo).get_contents()) do n[#n + 1] = i.name .. " " .. car.get_item_count(i.name) end
  local fuel = car.get_fuel_inventory()
  for _, i in pairs(fuel and fuel.get_contents() or {}) do n[#n + 1] = i.name .. " " .. car.get_item_count(i.name) end
  return table.concat(n, ", ")
end

local function no_fuel(car)
  local fuel = car.get_fuel_inventory()
  return fuel and fuel.is_empty() and (not car.burner or car.burner.remaining_burning_fuel <= 0)
end

-- drive: {type="drive", position, radius=4}  近くの車か戦車に乗って走る。着いても乗ったまま。walk すると降りる
handlers.drive = function(c, task)
  local car = in_car(c, task)
  if not car then return end
  if no_fuel(car) then return finish(task, false, "the " .. car.name .. " has no fuel; insert some") end
  if game.tick % 10 == 0 then fend_off(c, car) end
  if car.health < car.max_health * CAR_WEAK and not task.unsafe then
    stop_char(c)
    return finish(task, false, car_health(car) .. " is low; repair it, or drive away with \"unsafe\":true")
  end
  local got = drive_to(c, car, task, pos_of(task.position), task.radius or 4)
  if got then
    stop_char(c)
    finish(task, got == "there", (got == "there" and "" or got .. "; ") .. string.format("now at (%.0f, %.0f), ", car.position.x, car.position.y) .. car_health(car) .. ", " .. car_load(car))
  end
end

-- assault: {type="assault", position, radius=40}  戦車で、その範囲の巣とワームを大砲で落とす。
-- 大砲の届く端で、車体を帰り道へ向けて撃つ。寄ってくる虫は機関銃で撃つ。
-- 群れが寄るか傷んだら、始めた所まで引き込み、repair-pack を持っていれば直してまた攻める。
-- 始める所に、通り道を空けてタレットを 8 台ほど並べておく
handlers.assault = function(c, task)
  local car = in_car(c, task)
  if not car then return end
  local s, center, radius = car.surface, pos_of(task.position), task.radius or 40
  local function count()
    return s.count_entities_filtered { type = STRUCTURES, force = "enemy", position = center, radius = radius }
  end
  if not task.home then
    local guns = car_guns(car)
    if not guns["tank-cannon"] then return finish(task, false, "assault needs a tank with cannon shells loaded") end
    if no_fuel(car) then return finish(task, false, "the tank has no fuel") end
    if not s.is_chunk_generated { math.floor(center.x / 32), math.floor(center.y / 32) } then return finish(task, false, "nobody has seen that place yet") end
    task.home, task.first, task.began = { x = car.position.x, y = car.position.y }, count(), game.tick
  end
  local function result(ok, why)
    stop_char(c)
    finish(task, ok, string.format("%s; nests and worms %d -> %d in %.0f s; at (%.0f, %.0f), %s, %s", why .. (task.repaired and string.format(" (went back to repair %d times)", task.repaired) or ""), task.first, count(), (game.tick - task.began) / 60, car.position.x, car.position.y, car_health(car), car_load(car)))
  end
  task.trail = task.trail or { task.home }
  if not task.away and dist(car.position, task.trail[#task.trail]) > 3 then
    -- 戻った分は、道に重ねない
    if #task.trail > 1 and dist(car.position, task.trail[#task.trail - 1]) < 3 then task.trail[#task.trail] = nil
    else task.trail[#task.trail + 1] = { x = car.position.x, y = car.position.y } end
  end
  if task.away then
    if game.tick % 10 == 0 then fend_off(c, car) end
    local got = follow_back(c, car, task.trail)
    if not got then return end
    if not task.weak or c.get_item_count("repair-pack") == 0 then
      return result(false, task.away .. ", fell back to the start" .. (task.weak and "; repair the tank and go again" or ""))
    end
    if car.health < car.max_health * 0.95 then
      mend(c, car)
      return
    end
    -- 追ってきた群れは、起点のタレットと一緒に倒してから出る
    if s.count_entities_filtered { type = "unit", force = "enemy", position = car.position, radius = 25, limit = 1 } > 0 then return end
    task.repaired = (task.repaired or 0) + 1
    local left = count()
    task.stale = task.last_left and task.last_left - left < 2 and (task.stale or 0) + 1 or 0
    task.last_left = left
    if task.stale >= 3 then return result(false, "no progress, new enemies come faster than the tank kills them; this nest needs a front line of laser turrets") end
    task.nudged = nil
    task.away, task.weak, task.asked, task.path, task.wider, task.goal = nil, nil, nil, nil, nil, nil
    return
  end
  local guns = car_guns(car)
  local cannon = guns["tank-cannon"]
  local function fall_back(why)
    task.away, task.asked, task.path, task.wider, task.stuck, task.backing, task.last_pos = why, nil, nil, nil, nil, nil, nil
  end
  if car.health < car.max_health * ((task.crowd or 0) >= 5 and 0.92 or (task.crowd or 0) >= 3 and 0.8 or 0.65) then
    task.weak = true
    return fall_back("the tank was damaged")
  end
  if not cannon then return fall_back("out of cannon shells") end
  if game.tick - task.began > (task.ticks or 36000) then return fall_back("time up") end
  if game.tick % 10 == 0 or not task.looked then
    task.looked = true
    local all = s.find_entities_filtered { type = STRUCTURES, force = "enemy", position = center, radius = radius }
    -- 大砲の届く中では、いちばん遠くまで撃ってくるワームから落とす
    local worms, reach = {}, 0
    for _, e in pairs(all) do
      if e.type == "turret" and dist(e.position, car.position) < cannon.range - 1 then
        local far = e.prototype.attack_parameters.range
        if far > reach then worms, reach = {}, far end
        if far == reach then worms[#worms + 1] = e end
      end
    end
    task.aim = closest(#worms > 0 and worms or all, car.position)
    local units = s.find_entities_filtered { type = "unit", force = "enemy", position = car.position, radius = 25 }
    if not task.aim and #units == 0 then return result(true, "cleared") end
    task.crowd = #units
    local mg = guns["tank-machine-gun"]
    local near, nd = closest(units, car.position)
    -- 群れには範囲に効く榴弾。近すぎると自分も傷む
    if #units >= 5 and nd > 7 and cannon.ammo:find("explosive", 1, true) then
      fire_at(c, car, cannon, near)
    elseif near and mg and nd < mg.range - 1 then
      fire_at(c, car, mg, near)
    elseif near and nd < cannon.range - 1 and nd > 6 and not mg then
      fire_at(c, car, cannon, near)
    elseif task.aim and dist(task.aim.position, car.position) < cannon.range - 1 then
      fire_at(c, car, cannon, task.aim)
    else
      fire_at(c)
    end
  end
  local aim = task.aim
  if not aim or not aim.valid then halt_car(c, car) return end
  local edge = closest(s.find_entities_filtered { type = STRUCTURES, force = "enemy", position = car.position, radius = cannon.range + 4 }, car.position)
  local d = edge and dist(edge.position, car.position) or math.huge
  if d > cannon.range - 1.5 then
    if task.goal ~= aim.unit_number then
      task.goal, task.asked, task.path, task.wider = aim.unit_number, nil, nil, nil
    end
    task.speed = d < cannon.range + 4 and 0.05 or 0.2
    local got = drive_to(c, car, task, { x = aim.position.x, y = aim.position.y }, 8)
    if got and got ~= "there" then return fall_back(got) end
    return
  end
  task.goal = nil
  -- 車体を帰り道へ向けて撃ち、近すぎれば少し出る。砲塔は車体と別に回る
  follow_back(c, car, task.trail, d < cannon.range - 2.5 and 0.05 or 0)
end

-- tick ---------------------------------------------------------------

-- 見張り: 作業中に敵が近くに入ったら、少し映してから作業を棚上げして時間を止め、Claude に返す。
-- 同じ遭遇で何度も止めないよう、敵が見えなくなるまでは一度きりにする。
local GUARD_RADIUS = 24
local GUARD_DELAY = 45
-- 戦っている最中の作業は、敵が近いだけでは止めない
local FIGHTING = { shoot = true, fort = true }
local function suspend(c, msg)
  for _, t in ipairs(storage.queue) do
    if t.type == "walk" then t.path_requested, t.path, t.path_failed, t.wp, t.ticks, t.last_pos, t.near = nil, nil, nil, nil, nil, nil, nil end
  end
  storage.suspended = storage.queue
  storage.queue = {}
  stop_char(c)
  storage.done = storage.done or {}
  table.insert(storage.done, { type = "interrupted", ok = false,
    msg = msg .. "; " .. #storage.suspended .. " tasks suspended (resume to continue)" })
  log_line("interrupted: " .. msg)
end

-- 普通のプレイの「攻撃されています」の警告に当たる。自分の建物が敵に攻撃されたら、どこでも止める。
-- 攻撃が 10 秒途切れるまでは同じ襲撃とみなし、一度だけ止める。
local ATTACK_QUIET = 600
-- つむぎ自身が受けた傷。積んだ作業の間の合計を覚えておき、結果に添える
local function on_hurt(event)
  local e = event.entity
  if event.final_damage_amount <= 0 then return end
  local h = storage.hurt or { lost = 0, low = e.max_health, by = {} }
  storage.hurt = h
  h.lost = h.lost + event.final_damage_amount
  h.low = math.min(h.low, e.health)
  h.last = game.tick
  h.by[event.cause and event.cause.valid and event.cause.name or event.damage_type.name] = true
  if event.cause and event.cause.valid and event.cause.type == "unit" then storage.bitten = game.tick end
end

-- つむぎ号への傷。1 分途切れるまでは同じ一続きとみなし、地上の作業を一度だけ止める
local SHIP_QUIET = 3600
local function ship_hit(pf, at, name)
  local a = storage.ship_attack
  if not a or game.tick - a.last > SHIP_QUIET then
    a = { names = {} }
    storage.ship_attack = a
  end
  a.last, a.platform, a.position = game.tick, pf.name, { x = at.x, y = at.y }
  a.names[name] = true
end

-- 足場の傷には、知らせてくれるイベントがない
local function watch_tiles()
  if game.tick % 60 ~= 0 then return end
  storage.hurt_tiles = storage.hurt_tiles or {}
  for _, pf in pairs(game.forces.player.platforms) do
    if pf.valid and pf.surface then
      local sum, worst = 0, nil
      for _, t in pairs(pf.damaged_tiles) do
        sum = sum + t.damage
        if not worst or t.damage > worst.damage then worst = t end
      end
      if sum > (storage.hurt_tiles[pf.index] or sum) then ship_hit(pf, worst.position, "space-platform-foundation") end
      storage.hurt_tiles[pf.index] = sum
    end
  end
end

local function ship_alert(c, task)
  local a = storage.ship_attack
  if not a or a.alerted or not task then return end
  -- その船を見ながらの作業なら、絵と結果で分かる
  if task.on == a.platform or task.platform == a.platform then a.alerted = true return end
  a.alerted = true
  local names = {}
  for n in pairs(a.names) do names[#names + 1] = n end
  suspend(c, string.format("space platform %s is being hit: %s at (%.1f, %.1f)", a.platform, table.concat(names, ", "), a.position.x, a.position.y))
end

local function on_damaged(event)
  local e = event.entity
  if e.valid and e == storage.char then return on_hurt(event) end
  if e.valid and e.force.name == "player" and e.surface.platform and event.final_damage_amount > 0 then
    return ship_hit(e.surface.platform, e.position, e.name)
  end
  if not (e.valid and e.force.name == "player" and event.force and event.force.name == "enemy") then return end
  -- 襲撃は虫（unit）が来ること。ワームや地面に残った酸の火は、こちらが巣を攻めた跡なので数えない
  if not (event.cause and event.cause.valid and event.cause.type == "unit") then return end
  if e.type == "character" then return end
  local a = storage.attack
  if not a or game.tick - a.last > ATTACK_QUIET then
    a = { first = game.tick, hits = 0, names = {} }
    storage.attack = a
  end
  a.last = game.tick
  a.hits = a.hits + 1
  a.position = { x = e.position.x, y = e.position.y }
  a.surface = e.surface.name
  a.names[e.name] = true
end

-- 遠くて、近くに撃てるタレットがそろい、まだ何も壊されていない襲撃では作業を止めない。
-- 第 55 話は、守れている遠い壁の襲撃で 10 回以上止まった
local HELD_FAR, HELD_RADIUS, HELD_TURRETS = 100, 25, 3
local function held_far_away(c, a)
  if a.lost then return false end
  if a.surface == c.surface.name and dist(a.position, c.position) < HELD_FAR then return false end
  local s, ready = game.surfaces[a.surface], 0
  for _, t in pairs(s and s.find_entities_filtered { type = { "ammo-turret", "electric-turret" }, force = c.force, position = a.position, radius = HELD_RADIUS } or {}) do
    local ammo = t.type == "ammo-turret" and t.get_inventory(defines.inventory.turret_ammo)
    if ammo and ammo.get_item_count() >= 3 or not ammo and t.energy > t.electric_buffer_size * 0.2 then ready = ready + 1 end
    if ready >= HELD_TURRETS then return true end
  end
  return false
end

local function attack_alert(c, task)
  local a = storage.attack
  if not a or a.alerted or not task or FIGHTING[task.type] then return end
  local names = {}
  for n in pairs(a.names) do names[#names + 1] = n end
  if held_far_away(c, a) then
    if not a.held then
      a.held = true
      storage.held = storage.held or {}
      table.insert(storage.held, string.format("%s (%.0f, %.0f) %s", a.surface, a.position.x, a.position.y, table.concat(names, ", ")))
    end
    return
  end
  a.alerted = true
  suspend(c, string.format("under attack: %s at (%.1f, %.1f), %s", table.concat(names, ", "), a.position.x, a.position.y,
    a.surface == c.surface.name and string.format("%d tiles from you", dist(a.position, c.position)) or "on " .. a.surface .. ", far from you"))
end

local HURT_RECENT = 60
local function hurt_alert(c, task)
  local h = storage.hurt
  if c.health > c.max_health * 0.7 then storage.low_alerted = nil end
  if not h or not task or game.tick - (h.last or 0) > HURT_RECENT then return false end
  local by = {}
  for n in pairs(h.by) do by[#by + 1] = n end
  local health = string.format("health %d/%d (hurt by %s)", c.health, c.max_health, table.concat(by, ", "))
  -- 体力が半分を切ったら、相手や作業によらず止める。戻るまでは一度きり
  if c.health < c.max_health / 2 and not storage.low_alerted and task.type ~= "fort" then
    storage.low_alerted, storage.bitten_alert = true, game.tick
    suspend(c, "you are badly hurt, " .. health)
    return true
  end
  -- 見張りが一度知らせた後に別の群れが来ても、噛まれたら知らせ直す（第 37 話）。
  -- 逃げている walk（unsafe）と、撃っている間は止めない
  if storage.guard ~= false and not FIGHTING[task.type] and not (task.type == "walk" and task.unsafe)
    and storage.bitten and game.tick - storage.bitten < HURT_RECENT
    and game.tick - (storage.bitten_alert or -math.huge) > ATTACK_QUIET then
    storage.bitten_alert, storage.enemy_handled = game.tick, true
    suspend(c, "you are being bitten, " .. health)
    return true
  end
  return false
end

local function guard(c, task)
  if game.tick % 15 ~= 0 or c.vehicle then return end
  if hurt_alert(c, task) or storage.guard == false then return end
  attack_alert(c, task)
  ship_alert(c, storage.queue[1])
  task = storage.queue[1]
  local units = c.surface.find_entities_filtered { type = "unit", force = "enemy", position = c.position, radius = GUARD_RADIUS }
  if #units == 0 then
    storage.enemy_seen, storage.enemy_handled = nil, nil
    return
  end
  if storage.enemy_handled or not task or FIGHTING[task.type] then return end
  storage.enemy_seen = storage.enemy_seen or game.tick
  if game.tick - storage.enemy_seen < GUARD_DELAY then return end
  local sx, sy, near = 0, 0, nil
  for _, u in pairs(units) do
    sx, sy = sx + u.position.x, sy + u.position.y
    local d = dist(u.position, c.position)
    if not near or d < near then near = d end
  end
  local where = string.format("(%.1f, %.1f)", sx / #units, sy / #units)
  storage.enemy_handled = true
  -- 1 匹と聞いて撃ち続け、後ろの群れに倒された（第 58 話）
  local kinds, behind = {}, {}
  for _, u in pairs(c.surface.find_entities_filtered { type = "unit", force = "enemy", position = c.position, radius = GUARD_RADIUS * 2 }) do kinds[u.name] = (kinds[u.name] or 0) + 1 end
  for name, n in pairs(kinds) do behind[#behind + 1] = name .. " " .. n end
  table.sort(behind)
  suspend(c, #units .. " enemies around " .. where .. ", nearest " .. math.floor(near) .. " tiles (within " .. GUARD_RADIUS * 2 .. " tiles: " .. table.concat(behind, ", ") .. ")")
end

-- 酸よけ: 止まってする作業（置く・入れる・撃つ・待つなど）の途中で足元に酸（ワームの酸の火）があれば、火のない近くへずれる。
-- 立ち止まったまま酸を浴び続けていた（第 22 話の後でユーザーから）。歩いている間は around_acid がよける
local function dodge_acid(c, task)
  if game.tick % 15 ~= 0 or not task or task.type == "walk" or c.vehicle then return end
  local s = c.surface
  local fires = s.find_entities_filtered { type = "fire", position = c.position, radius = 1.5 }
  if #fires == 0 then return end
  -- 火の真ん中から離れる向きへ 3〜6 マス、火がなく立てる升を探す
  local fx, fy = 0, 0
  for _, f in pairs(fires) do fx, fy = fx + f.position.x, fy + f.position.y end
  fx, fy = fx / #fires, fy / #fires
  local ax, ay = c.position.x - fx, c.position.y - fy
  local base = (ax == 0 and ay == 0) and 0 or math.atan2(ay, ax)
  local to
  for _, step in ipairs { 3, 4.5, 6 } do
    for k = 0, 7 do
      local ang = base + ((k % 2 == 0) and 1 or -1) * math.floor((k + 1) / 2) * math.pi / 4
      local q = { x = c.position.x + step * math.cos(ang), y = c.position.y + step * math.sin(ang) }
      local ok = s.find_non_colliding_position("character", q, 1, 0.25)
      if ok and #s.find_entities_filtered { type = "fire", position = ok, radius = 2 } == 0 then to = ok break end
    end
    if to then break end
  end
  if not to then return end
  stop_char(c)
  table.insert(storage.queue, 1, { type = "walk", position = to, radius = 0.5, unsafe = true })
  storage.done = storage.done or {}
  table.insert(storage.done, { type = "dodge", ok = true,
    msg = string.format("standing in acid at (%.1f, %.1f) during %s; stepped to (%.1f, %.1f), then the task continues", c.position.x, c.position.y, task.type, to.x, to.y) })
  log_line("dodge acid during " .. task.type)
end

-- 戦いのカメラ: 撃ち合いが画面の外で始まると、山場が映らない（第 76 話）。
-- 守りの撃ち合いで話の途中に絵が動かないよう（第 77 話）、巣・ワーム・縄張りの持ち主を撃ち始めた時だけ向け、後は虫との撃ち合いが続く間も映す。
local FIGHT_REACH, FIGHT_NEAR, FIGHT_HOLD = 60, 30, 180
local CAM_MIN_ZOOM, CAM_WITH_ME_ZOOM, CAM_EASE, CAM_MARGIN = 0.45, 0.6, 0.12, 6
local BIG_FOES = { segment = true, ["segmented-unit"] = true, ["unit-spawner"] = true, turret = true }

-- 戦っている物の左上と右下。戦っていなければ nil
local function fight_box(c)
  local box, boss = nil, false
  local function add(p)
    box = box or { x1 = p.x, y1 = p.y, x2 = p.x, y2 = p.y }
    box.x1, box.y1 = math.min(box.x1, p.x), math.min(box.y1, p.y)
    box.x2, box.y2 = math.max(box.x2, p.x), math.max(box.y2, p.y)
  end
  local heads = c.surface.find_entities_filtered { type = "segmented-unit", position = c.position, radius = FIGHT_REACH * 2 }
  for _, t in pairs(c.surface.find_entities_filtered { type = { "ammo-turret", "electric-turret", "fluid-turret", "artillery-turret" }, force = c.force, position = c.position, radius = FIGHT_REACH }) do
    local foe = t.shooting_target
    if foe and foe.valid then
      add(t.position)
      -- 長距離砲は遠くの巣をふだんから撃つので、合図にしない
      if t.type ~= "artillery-turret" then
        add(foe.position)
        boss = boss or BIG_FOES[foe.type]
      end
    end
    for _, h in pairs(t.type ~= "artillery-turret" and heads or {}) do
      if dist(h.position, t.position) < FIGHT_NEAR and c.force.is_chunk_visible(c.surface, { math.floor(h.position.x / 32), math.floor(h.position.y / 32) }) then
        add(t.position)
        add(h.position)
        boss = true
      end
    end
  end
  local mine = c.shooting_state.state ~= defines.shooting.not_shooting and c.shooting_state.position
  if mine and dist(mine, c.position) < FIGHT_REACH then add(mine) end
  return (boss or storage.fight) and box or nil
end

local function fit_zoom(box)
  return math.min(1280 / 32 / (box.x2 - box.x1 + CAM_MARGIN * 2), 720 / 32 / (box.y2 - box.y1 + CAM_MARGIN * 2))
end

local function fight_camera(c, normal)
  local f = storage.fight
  if game.tick % 16 == 0 then
    local box = fight_box(c)
    if box then
      f = { box = box, last = game.tick, surface = c.surface.name }
      storage.fight = f
    end
  end
  if f and (game.tick - f.last > FIGHT_HOLD or f.surface ~= c.surface.name) then f, storage.fight = nil, nil end
  local cam = storage.cam
  if cam and cam.surface ~= c.surface.name then cam, storage.cam = nil, nil end
  if not f and not cam then return nil end
  local to, zoom = c.position, normal
  if f then
    local b, p = f.box, c.position
    local with = { x1 = math.min(b.x1, p.x), y1 = math.min(b.y1, p.y), x2 = math.max(b.x2, p.x), y2 = math.max(b.y2, p.y) }
    -- つむぎまで入れると小さくなりすぎるなら、戦いだけを映す
    if fit_zoom(with) >= CAM_WITH_ME_ZOOM then b = with end
    to = { x = (b.x1 + b.x2) / 2, y = (b.y1 + b.y2) / 2 }
    zoom = math.max(CAM_MIN_ZOOM, math.min(normal, fit_zoom(b)))
  end
  cam = cam or { x = c.position.x, y = c.position.y, zoom = normal, surface = c.surface.name }
  cam.x, cam.y = cam.x + (to.x - cam.x) * CAM_EASE, cam.y + (to.y - cam.y) * CAM_EASE
  cam.zoom = cam.zoom + (zoom - cam.zoom) * CAM_EASE
  if not f and dist(cam, c.position) < 0.7 and math.abs(cam.zoom - normal) < 0.01 then cam = nil end
  storage.cam = cam
  return cam
end

-- 録画: storage.rec = {dir=..., every=n} の間、n tick おきにカメラ役の画面を撮る。
-- RCON の往復で撮ると間隔が 28 tick ほどに開き、早回しがカクつくので、ゲームの中で撮る。
local function record_frame()
  local rec = storage.rec
  if not rec then return end
  -- 発車を待つ間は動画で 1 秒に縮むので、まばらに撮る
  local q = storage.queue and storage.queue[1]
  local waiting = q and q.type == "ride" and q.boarded and not q.departed
  -- 荷物が降りる所は、動画で等速に見せるので細かく撮る。割り込みで drop が棚上げされたら、元の絵に戻す
  local film = q and q.type == "drop" and storage.film
  if game.tick % (waiting and rec.every * 15 or film and 2 or rec.every) ~= 0 then return end
  local p = game.connected_players[1]
  local c = char()
  if not (p and c) then return end
  -- 夜は「夜と分かる程度」に暗さを抑える（daytime: 0=正午, 0.5=真夜中）
  local s, at, zoom = c.surface, c.position, rec.zoom or 1.1
  local cam = not film and not rec.on and fight_camera(c, zoom)
  if film then
    s, at = film.surface, film.position
  elseif rec.on then
    s, at = surface_of(c, rec), rec.position
  elseif cam then
    at, zoom = { x = cam.x, y = cam.y }, cam.zoom
  end
  -- centered_on は別の星へついて行かないので、カメラの窓も映している所へ移す
  if p.controller_type == defines.controllers.spectator then
    local follow = not film and not rec.on and not cam and c or nil
    if p.surface ~= s or not follow and dist(p.position, at) > 1 then
      p.centered_on = nil
      p.teleport(at, s)
    end
    if follow and p.centered_on ~= follow then p.centered_on = follow end
  end
  local d = s.daytime
  if d > 0.5 then d = 1 - d end
  game.take_screenshot { player = p, surface = s, daytime = math.min(d, 0.32), position = at, resolution = { 1280, 720 },
    zoom = zoom, show_gui = true, show_entity_info = true, quality = 85,
    path = string.format("%s/%08d.jpg", rec.dir, game.tick) }
end

-- 列車の記録: 駅に着いた時刻・積み荷の量の移り変わり・駅から駅までかかった時間。act.py trains が出発までの見積もりと片道の時間に使う
local function cargo_total(t)
  local n = 0
  for _, v in pairs(t.get_fluid_contents()) do n = n + v end
  for _, v in pairs(t.get_contents()) do n = n + (v.count or 0) end
  return n
end

local function sample_trains()
  if game.tick % 60 ~= 0 then return end
  local rec = storage.train_rec or {}
  storage.train_rec = rec
  storage.trips = storage.trips or {}
  for _, t in pairs(game.train_manager.get_trains {}) do
    local key = tostring(t.id)
    local r = rec[key] or {}
    rec[key] = r
    local st = t.state == defines.train_state.wait_station and t.station and t.station.valid and t.station.backer_name or nil
    if st and r.at ~= st then
      if r.left_from and r.left_tick then storage.trips[r.left_from .. "→" .. st] = math.floor((game.tick - r.left_tick) / 60) end
      r.at, r.arrived, r.samples = st, game.tick, {}
    elseif not st and r.at then
      r.left_from, r.left_tick, r.at = r.at, game.tick, nil
    end
    if t.state ~= defines.train_state.wait_signal then r.halted = nil
    elseif not r.halted then r.halted = { since = game.tick } end
    if st then
      table.insert(r.samples, { game.tick, cargo_total(t) })
      if #r.samples > 20 then table.remove(r.samples, 1) end
    end
  end
end

-- 設備の状態の数え上げ。act.py bottleneck が、直近 2〜4 分にどれだけ動いたかを見るのに使う
local TALLY_EVERY, TALLY_WINDOW = 300, 7200
local TALLY_TYPES = { "assembling-machine", "furnace", "mining-drill", "lab" }

local function tally_machines()
  if game.tick % TALLY_EVERY ~= 0 then return end
  local t = storage.tally
  if not t or game.tick - t.start >= TALLY_WINDOW then
    t = { start = game.tick, now = {}, before = t and t.now or {} }
    storage.tally = t
  end
  for _, s in pairs(game.surfaces) do
    for _, e in pairs(s.find_entities_filtered { force = "player", type = TALLY_TYPES }) do
      local by = t.now[e.unit_number] or {}
      t.now[e.unit_number] = by
      by[e.status or 0] = (by[e.status or 0] or 0) + 1
    end
  end
end

local function on_tick()
  record_frame()
  sample_trains()
  tally_machines()
  watch_tiles()
  local c = char()
  if not c then
    if not storage.death then return end
    c = spawn_char(false)
    log_line("respawned at " .. serpent.line(c.position))
  end
  -- キャラはプレイヤーにつながっていないので、普通のプレイヤーのように歩いた所のまわりを地図に記録させる
  if game.tick % 60 == 0 then
    local p = c.position
    -- 死んだ時は、最後にいた星で作り直す
    if c.surface.planet then storage.home = c.surface.name end
    c.force.chart(c.surface, { { p.x - 96, p.y - 96 }, { p.x + 96, p.y + 96 } })
  end
  local q = storage.queue
  -- 見張り: 操る側（act.py）から 30 秒以上問い合わせがなければ、落ちたとみなして行動を捨てて止める
  if q[1] and storage.last_contact and game.tick - storage.last_contact > 1800 then
    storage.queue = {}
    stop_char(c)
    game.tick_paused = true
    log_line("watchdog: no contact, paused")
    return
  end
  local task = q[1]
  guard(c, task)
  dodge_acid(c, storage.queue[1])
  task = storage.queue[1]
  q = storage.queue
  if not task then
    stop_char(c)
    if storage.auto_pause and c.crafting_queue_size == 0 then
      game.tick_paused = true
    end
    return
  end
  if STANDING[task.type] and not task.on and not c.walking_state.walking then
    storage.stood = storage.stood or {}
    storage.stood[task.type] = (storage.stood[task.type] or 0) + 1
  end
  local h = handlers[task.type]
  if not h then
    finish(task, false, "unknown task type " .. tostring(task.type))
  else
    -- タスクの形の誤り（position の付け忘れなど）でサーバーごと落とさず、FAIL で返す
    local ok, err = pcall(h, c, task)
    if not ok then
      stop_char(c)
      finish(task, false, "error: " .. tostring(err))
    end
  end
  if task.done then
    table.remove(q, 1)
    storage.done = storage.done or {}
    table.insert(storage.done, task)
    if #storage.done > 50 then table.remove(storage.done, 1) end
    if not task.ok and storage.stop_on_fail and not task.optional then
      storage.queue = {}
    end
  end
end

local DIR_NAME = {}
for k, v in pairs(defines.direction) do DIR_NAME[v] = k end

-- 壊された建物を覚えておく。普通のプレイでは残骸と「破壊されました」の警告で場所が分かるので、置き直す手がかりに出す
local function remember_lost(e)
  if e.force.name ~= "player" or e.type == "character" or e.type == "entity-ghost" then return end
  -- 宇宙から降りた荷物の箱は、空になると壊れて消える
  if e.name == "cargo-pod-container" or e.type == "cargo-pod" then return end
  local lost = storage.lost or {}
  local rec = { name = e.name, position = { x = e.position.x, y = e.position.y }, direction = DIR_NAME[e.direction], tick = game.tick, surface = e.surface.name }
  if e.type == "assembling-machine" and e.get_recipe() then rec.recipe = e.get_recipe().name end
  if e.type == "inserter" and e.use_filters then rec.filter = e.get_filter(1) and e.get_filter(1).name end
  lost[#lost + 1] = rec
  if #lost > 300 then table.remove(lost, 1) end
  storage.lost = lost
end

-- 新しくできた巣。画面では「敵の拠点を発見」の警告が一瞬出るだけなので、次の操作の後に知らせる分を覚える
local function on_base_built(event)
  local e = event.entity
  if not e.valid or e.type ~= "unit-spawner" then return end
  if not game.forces.player.is_chunk_visible(e.surface, { math.floor(e.position.x / 32), math.floor(e.position.y / 32) }) then return end
  storage.new_nests = storage.new_nests or {}
  table.insert(storage.new_nests, { surface = e.surface.name, position = { x = e.position.x, y = e.position.y } })
end

local function on_died(event)
  local e = event.entity
  if e.valid then remember_lost(e) end
  local a = storage.attack
  if a and e.valid and e.force.name == "player" and e.surface.name == a.surface and dist(e.position, a.position) < HELD_RADIUS then a.lost = true end
  if not (storage.char and e == storage.char) then return end
  local by = event.cause and event.cause.valid and event.cause.name or "unknown"
  storage.death = { tick = game.tick, position = e.position, cause = by }
  storage.deaths = (storage.deaths or 0) + 1
  storage.queue = {}
  storage.done = storage.done or {}
  table.insert(storage.done, { type = "died", ok = false,
    msg = "died at " .. serpent.line(e.position) .. " by " .. by .. "; respawned at spawn, items are in the character-corpse" })
  log_line("died by " .. by)
end

local function on_robot_built(event)
  local e = event.entity
  local key = e.surface.name .. " " .. e.position.x .. " " .. e.position.y
  local bar = storage.ghost_bars and storage.ghost_bars[key]
  if not bar then return end
  storage.ghost_bars[key] = nil
  local inv = e.get_inventory(defines.inventory.chest)
  if inv then inv.set_bar(bar + 1) end
end

local function on_path(event)
  local waiting = storage.path_waiting or {}
  local task = waiting[event.id]
  if not task then return end
  waiting[event.id] = nil
  local c = char()
  if event.path then task.path = c and not task.fine and ride_belts(c, event.path) or event.path else task.path_failed = true end
end

-- ロボットの荷物 -------------------------------------------------------

local CARRY_EVERY, CARRY_MINUTES = 30, 10

local function place_name(e)
  if e.type == "character" then return "つむぎ" end
  return string.format("%s (%g, %g)", e.name, e.position.x, e.position.y)
end

-- 荷を持った時を 1 回と数える。空で飛んでいた時の行き先が、荷の出どころ
local function count_carried()
  local book = storage.carried or { seen = {}, minutes = {} }
  storage.carried = book
  local minute = math.floor(game.tick / 3600)
  if not book.minutes[minute] then
    book.minutes[minute] = {}
    for m in pairs(book.minutes) do
      if m <= minute - CARRY_MINUTES then book.minutes[m] = nil end
    end
  end
  local now, seen = book.minutes[minute], {}
  for surface, nets in pairs(game.forces.player.logistic_networks) do
    for _, net in pairs(nets) do
      for _, bot_e in pairs(net.logistic_robots) do
        local order = bot_e.robot_order_queue[1]
        local target = order and order.target
        if target and target.valid then
          local id, old = bot_e.unit_number, book.seen[bot_e.unit_number]
          local stack = bot_e.get_inventory(defines.inventory.robot_cargo)[1]
          if not stack.valid_for_read then
            seen[id] = { from = place_name(target) }
          else
            local to = place_name(target)
            if old and (old.item ~= stack.name or old.to ~= to) then
              local key = table.concat({ surface, stack.name, old.from or "?", to }, "|")
              now[key] = (now[key] or 0) + stack.count
            end
            seen[id] = { item = stack.name, to = to, from = old and old.from }
          end
        end
      end
    end
  end
  book.seen = seen
end

local function carried(surface)
  local sum, first = {}, math.huge
  for m, flows in pairs(storage.carried and storage.carried.minutes or {}) do
    first = math.min(first, m)
    for key, n in pairs(flows) do sum[key] = (sum[key] or 0) + n end
  end
  local out = {}
  for key, n in pairs(sum) do
    local on, item, from, to = key:match("^(.-)|(.-)|(.-)|(.+)$")
    if on == surface then out[#out + 1] = { item = item, from = from, to = to, n = n } end
  end
  return helpers.table_to_json({ minutes = first < math.huge and game.tick / 3600 - first or 0, flows = out })
end

-- remote -------------------------------------------------------------

local function status()
  storage.last_contact = game.tick
  local c = char()
  -- ゲームが止まっている間に死ぬと on_tick が回らないので、問い合わせの時にも作り直す
  if not c and storage.death then
    c = spawn_char(false)
    log_line("respawned at " .. serpent.line(c.position))
  end
  if not c then return helpers.table_to_json({ error = "no character" }) end
  local crafting = {}
  if c.crafting_queue then
    for _, it in pairs(c.crafting_queue) do crafting[#crafting + 1] = it.count .. "x " .. it.recipe end
  end
  local done = {}
  for _, t in pairs(storage.done or {}) do
    done[#done + 1] = { type = t.type, ok = t.ok, msg = t.msg }
  end
  storage.done = {}
  local held = storage.held
  storage.held = nil
  return helpers.table_to_json({
    tick = game.tick,
    paused = game.tick_paused,
    position = c.position,
    inventory = inventory_table(c),
    crafting = crafting,
    queue = #storage.queue,
    suspended = (function()
      local t = {}
      for _, x in ipairs(storage.suspended or {}) do t[#t + 1] = x.type end
      return t
    end)(),
    health = math.floor(c.health),
    max_health = c.max_health,
    hurt = storage.hurt and { lost = math.floor(storage.hurt.lost + 0.5), low = math.floor(storage.hurt.low), by = (function()
      local t = {}
      for n in pairs(storage.hurt.by) do t[#t + 1] = n end
      return t
    end)() } or nil,
    deaths = storage.deaths or 0,
    last_death = storage.death,
    current = storage.queue[1] and storage.queue[1].type or nil,
    damaged = #damaged_near(c, 30),
    held_hurt = (function()
      local t, main = {}, c.get_main_inventory()
      for i = 1, #main do
        local st = main[i]
        if st.valid_for_read and st.health < 1 and st.prototype.place_result then
          local x = t[st.name] or { n = 0, low = 1 }
          t[st.name] = { n = x.n + st.count, low = math.min(x.low, st.health) }
        end
      end
      return next(t) and t or nil
    end)(),
    under_attack = storage.attack and game.tick - storage.attack.last <= ATTACK_QUIET
      and { position = storage.attack.position, surface = storage.attack.surface ~= c.surface.name and storage.attack.surface or nil, since = storage.attack.first, last = storage.attack.last } or nil,
    finished = done,
    held = held,
    cam = storage.cam and storage.cam.surface == c.surface.name and storage.cam or nil,
    stood = storage.stood,
  })
end

bot.on_init = function()
  storage.queue = {}
  storage.log = {}
  storage.auto_pause = true
  storage.stop_on_fail = true
  spawn_char(true)
end

bot.events = {
  [defines.events.on_tick] = function(event)
    if event.tick % CARRY_EVERY == 0 then count_carried() end
    on_tick(event)
  end,
  [defines.events.on_script_path_request_finished] = on_path,
  [defines.events.on_entity_died] = on_died,
  [defines.events.on_biter_base_built] = on_base_built,
  [defines.events.on_entity_damaged] = on_damaged,
  [defines.events.on_robot_built_entity] = on_robot_built,
}

bot.add_remote_interface = function()
  remote.add_interface("claude", {
    trip = function(name, to)
      for _, pf in pairs(game.forces.player.platforms) do
        if pf.name == name and pf.hub then return trip_need(pf, to), trip_stock(pf) end
      end
    end,
    carried = carried,
    enqueue = function(json)
      local tasks = helpers.json_to_table(json)
      if tasks.type then tasks = { tasks } end
      for _, t in ipairs(tasks) do table.insert(storage.queue, t) end
      -- 新しい作業を積んだら棚上げ分は捨てる。wait だけなら戦いを見届ける間なので残す
      local only_wait = true
      for _, t in ipairs(tasks) do if t.type ~= "wait" then only_wait = false end end
      if #tasks > 0 and not only_wait then storage.suspended = nil end
      storage.last_contact = game.tick
      storage.hurt = nil
      game.tick_paused = false
      return #storage.queue
    end,
    clear = function()
      storage.queue = {}
      local c = char()
      if c then stop_char(c) end
    end,
    status = status,
    character = function() return char() end,
    respawn = function() spawn_char(false) end,
    resume = function()
      local back = storage.suspended or {}
      storage.suspended = nil
      for i = #back, 1, -1 do table.insert(storage.queue, 1, back[i]) end
      storage.last_contact = game.tick
      if #storage.queue > 0 then game.tick_paused = false end
      return #back
    end,
    set = function(key, value) storage[key] = value end,
    waiting_trains = function()
      local out = {}
      for id, r in pairs(storage.train_rec or {}) do out[id] = r.halted end
      return out
    end,
    told_train = function(id, kind)
      local r = storage.train_rec[tostring(id)]
      if r and r.halted then r.halted[kind] = true end
    end,
    train_info = function() return helpers.table_to_json({ rec = storage.train_rec or {}, trips = storage.trips or {}, tick = game.tick }) end,
  })
end

return bot
