local s = game.surfaces[1]
local ts = {}
for k, v in pairs(defines.train_state) do ts[v] = k end
local info = helpers.json_to_table(remote.call("claude", "train_info"))
local rec = info.rec or {}
local c = remote.call("claude", "character")
local run = 0.15
pcall(function() run = c.character_running_speed end)
local o = {}

local function cargo_total(t)
  local n = 0
  for _, v in pairs(t.get_fluid_contents()) do n = n + v end
  for _, v in pairs(t.get_contents()) do n = n + (v.count or 0) end
  return n
end

local function capacity(t)
  local n = 0
  for _, car in ipairs(t.carriages) do
    if car.type == "fluid-wagon" then n = n + car.get_fluid_capacity(1) end
  end
  return n
end

local function rate(r)
  local sm = r and r.samples
  if not sm or #sm < 3 then return nil end
  local a, b = sm[math.max(1, #sm - 5)], sm[#sm]
  if b[1] <= a[1] then return nil end
  return (b[2] - a[2]) / (b[1] - a[1])
end

local function eta(left, per_tick)
  if left <= 0 then return "もうすぐ" end
  if not per_tick or per_tick <= 0 then return "見積もれない（量がまだ動いていない）" end
  return string.format("あと約 %.0f 秒", left / per_tick / 60)
end

local function wait_text(t, wc, r)
  local cd = wc.condition
  local sig = cd and cd.first_signal
  local rt = rate(r)
  if wc.type == "time" then
    local gone = r and r.arrived and (info.tick - r.arrived) or 0
    return string.format("時間 %d 秒、あと約 %.0f 秒", math.floor(wc.ticks / 60), math.max(0, wc.ticks - gone) / 60)
  elseif (wc.type == "fluid_count" or wc.type == "item_count") and sig then
    local cur = wc.type == "fluid_count" and t.get_fluid_count(sig.name) or t.get_item_count(sig.name)
    local want = cd.constant or 0
    return string.format("%s %.0f/%d、%s", sig.name, cur, want, eta(want - cur, rt))
  elseif wc.type == "full" then
    local cap = capacity(t)
    local cur = cargo_total(t)
    if cap > 0 then return string.format("満タン %.0f/%.0f、%s", cur, cap, eta(cap - cur, rt)) end
    return "満タン（荷車の積み荷は見積もれない）"
  elseif wc.type == "empty" then
    local cur = cargo_total(t)
    return string.format("空まで %.0f、%s", cur, eta(cur, rt and -rt))
  elseif wc.type == "inactivity" then
    return string.format("荷の出し入れが %d 秒止まったら", math.floor((wc.ticks or 0) / 60))
  end
  return wc.type
end

for _, t in pairs(game.train_manager.get_trains { surface = s }) do
  local fs = t.front_stock
  local l = string.format("train %d at (%.0f,%.0f): %s, %s, speed %.2f", t.id, fs.position.x, fs.position.y,
    t.manual_mode and "manual" or "automatic", ts[t.state] or t.state, t.speed)
  local sc = t.schedule
  if sc and sc.records then
    local st = {}
    for i, r in ipairs(sc.records) do
      local w = {}
      for k, wc in ipairs(r.wait_conditions or {}) do
        local cd = wc.condition
        local cs = (cd and cd.first_signal) and (" " .. cd.first_signal.name .. (cd.comparator or "") .. tostring(cd.constant or "")) or ""
        w[#w + 1] = (k > 1 and (wc.compare_type == "or" and "または " or "かつ ") or "") .. wc.type .. cs .. (wc.ticks and (" " .. math.floor(wc.ticks / 60) .. "s") or "")
      end
      for _, wc in ipairs(r.wait_conditions or {}) do
        local n, cap = wc.type == "fluid_count" and wc.condition and (wc.condition.comparator == "≥" or wc.condition.comparator == ">=" or wc.condition.comparator == ">") and wc.condition.constant, capacity(t)
        if n and cap > 0 and n < cap * 0.9 then w[#w + 1] = string.format("【貨車には %d 入るのに、%d で出る】", cap, n) end
      end
      st[#st + 1] = (i == sc.current and ">" or "") .. (r.station or "?") .. "[" .. table.concat(w, " ") .. "]"
    end
    l = l .. "\n  schedule: " .. table.concat(st, " → ")
    if t.state == defines.train_state.wait_station and t.station and t.station.valid then
      local cur = sc.records[sc.current]
      local w = {}
      for _, wc in ipairs(cur and cur.wait_conditions or {}) do w[#w + 1] = wait_text(t, wc, rec[tostring(t.id)]) end
      local nxt = sc.records[sc.current % #sc.records + 1]
      l = l .. "\n  " .. t.station.backer_name .. " で待っている。出発まで: " .. (#w > 0 and table.concat(w, " / ") or "?") ..
        (nxt and ("。次は " .. nxt.station) or "")
    end
  else
    l = l .. "\n  schedule: none"
  end
  for _, car in ipairs(t.carriages) do
    local d = "  " .. car.name .. string.format(" (%.0f,%.0f)", car.position.x, car.position.y)
    local fi = car.get_fuel_inventory and car.get_fuel_inventory()
    if fi then
      local f = {}
      for _, it in pairs(fi.get_contents()) do f[#f + 1] = it.name .. "x" .. it.count end
      d = d .. " fuel=" .. (#f > 0 and table.concat(f, ",") or "EMPTY")
    end
    if car.type == "fluid-wagon" then
      local f = {}
      for k, v in pairs(car.get_fluid_contents()) do f[#f + 1] = string.format("%s %.0f", k, v) end
      d = d .. " fluid=" .. (#f > 0 and table.concat(f, ",") or "empty")
    end
    if car.type == "cargo-wagon" then
      local f = {}
      for _, it in pairs(car.get_inventory(defines.inventory.cargo_wagon).get_contents()) do f[#f + 1] = it.name .. "x" .. it.count end
      d = d .. " cargo=" .. (#f > 0 and table.concat(f, ",") or "empty")
    end
    l = l .. "\n" .. d
  end
  o[#o + 1] = l
end
local stops = {}
for _, e in pairs(s.find_entities_filtered { type = "train-stop" }) do
  local d = math.sqrt((e.position.x - c.position.x) ^ 2 + (e.position.y - c.position.y) ^ 2)
  stops[#stops + 1] = string.format("%s (%.0f,%.0f) ここから直線 %.0f マス・歩けば約 %.0f 秒", e.backer_name, e.position.x, e.position.y, d, d / run / 60)
end
o[#o + 1] = "stations: " .. (#stops > 0 and table.concat(stops, " / ") or "none")
local trips = {}
for k, v in pairs(info.trips or {}) do trips[#trips + 1] = k .. " " .. v .. " 秒" end
if #trips > 0 then o[#o + 1] = "片道にかかった時間（記録）: " .. table.concat(trips, " / ") end
rcon.print(table.concat(o, "\n"))
