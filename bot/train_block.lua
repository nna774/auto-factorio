local s = game.surfaces[1]
local wanted = NUDGE
local rec = remote.call("claude", "waiting_trains")
local names = {}
for k, v in pairs(defines.train_state) do names[v] = k end
local trains, rails = {}, {}
for _, t in pairs(game.train_manager.get_trains{surface = s, force = "player"}) do
  trains[#trains + 1] = t
  rails[t.id] = t.get_rails()
end
local function waiting(t) return t.state == defines.train_state.wait_signal end

local function holders(rail, me)
  local out = {}
  for _, t in pairs(trains) do
    if t.id ~= me.id then
      for _, r in pairs(rails[t.id]) do
        if r.valid and r.is_rail_in_same_rail_block_as(rail) then out[#out + 1] = t break end
      end
    end
  end
  return out
end

local function blockers(t)
  local path = t.path
  if not path or not path.valid then return {} end
  local all, last, seen = path.rails, nil, 0
  for _, r in pairs(rails[t.id]) do if r.valid then last = r break end end
  for i = path.current, path.size do
    local rail = all[i]
    if rail and rail.valid and last and not rail.is_rail_in_same_rail_block_as(last) then
      last, seen = rail, seen + 1
      local mine = false
      for _, r in pairs(rails[t.id]) do if r.valid and r.is_rail_in_same_rail_block_as(rail) then mine = true break end end
      if not mine then
        local h = holders(rail, t)
        if #h > 0 then return h end
      end
      if seen >= 12 then break end
    end
  end
  return {}
end

local by = {}
for _, t in pairs(trains) do if waiting(t) then by[t.id] = blockers(t) end end

local function ring(start)
  local best
  local function go(t, way, on)
    if best then return end
    for _, n in pairs(by[t.id] or {}) do
      if n.id == start.id then best = way return end
      if by[n.id] and not on[n.id] then
        on[n.id] = true
        local w = {table.unpack(way)}
        w[#w + 1] = n
        go(n, w, on)
      end
    end
  end
  go(start, {start}, {[start.id] = true})
  return best
end

local function label(t)
  local p = t.front_stock.position
  local n = {}
  for _, r in pairs(t.schedule and t.schedule.records or {}) do n[#n + 1] = r.station or "?" end
  return string.format("列車 %d（%s、(%.0f, %.0f)）", t.id, #n > 0 and table.concat(n, "・") or "時刻表なし", p.x, p.y)
end

local function why(t)
  if t.manual_mode then return "手動のまま止まっている" end
  if t.state == defines.train_state.wait_station then return (t.station and t.station.valid and t.station.backer_name or "駅") .. " で積みおろし中" end
  if t.state == defines.train_state.no_path or t.state == defines.train_state.path_lost then return "行き先への道がない" end
  if t.state == defines.train_state.destination_full then return "行き先の駅が満員で待っている" end
  if waiting(t) then return "これも信号待ち" end
  if t.speed == 0 then return names[t.state] .. " だが動いていない。燃料を見る" end
  return "走っている"
end

local told, out = {}, {}
for _, t in pairs(trains) do
  local sec = by[t.id] and rec[tostring(t.id)] and math.floor((game.tick - rec[tostring(t.id)].since) / 60)
  if sec and not told[t.id] then
    local loop = ring(t)
    if loop then
      local n, fresh = {}, false
      for _, x in pairs(loop) do
        told[x.id] = true
        n[#n + 1] = label(x)
        local r = rec[tostring(x.id)]
        if r and not r.ring then fresh = true end
      end
      if (not wanted or fresh and sec >= 10) then
        out[#out + 1] = "にらみ合い（待っていても動かない）: " .. table.concat(n, " → ") .. " → 最初に戻る"
        if wanted then for _, x in pairs(loop) do remote.call("claude", "told_train", x.id, "ring") end end
      end
    elseif not wanted or sec >= 300 and not rec[tostring(t.id)].long then
      local n = {}
      for _, x in pairs(by[t.id]) do n[#n + 1] = label(x) .. "、" .. why(x) end
      out[#out + 1] = string.format("信号で %d 秒待っている: %s。先にいるのは %s", sec, label(t), #n > 0 and table.concat(n, " / ") or "見つからない（信号の向きを見る）")
      if wanted then remote.call("claude", "told_train", t.id, "long") end
    end
  end
end
rcon.print(table.concat(out, "\n"))
