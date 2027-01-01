local want = ITEM
local s = game.surfaces[1]
local st = defines.entity_status
local groups, drills = {}, {}
for _, e in pairs(s.find_entities_filtered{type = "mining-drill", force = "player"}) do
  local ore = e.mining_target
  if ore and (want == "" or ore.name == want) then
    local mp = ore.prototype.mineable_properties
    if not ore.prototype.infinite_resource then
      local base = e.prototype.mining_speed * (1 + e.speed_bonus) / mp.mining_time * 60
      drills[#drills + 1] = {e = e, ore = ore.name, x = e.position.x, y = e.position.y, base = base, rate = base * (1 + e.productivity_bonus)}
    end
  end
end
for i, d in pairs(drills) do
  if not d.g then
    local g = {ore = d.ore, list = {}}
    groups[#groups + 1] = g
    d.g = g
    local queue = {d}
    while #queue > 0 do
      local a = table.remove(queue)
      g.list[#g.list + 1] = a
      for _, b in pairs(drills) do
        if not b.g and b.ore == g.ore and math.abs(a.x - b.x) <= 25 and math.abs(a.y - b.y) <= 25 then b.g = g queue[#queue + 1] = b end
      end
    end
  end
end
local o = {}
for _, g in pairs(groups) do
  local x1, y1, x2, y2 = 1e9, 1e9, -1e9, -1e9
  local work, full, other, rate, now, base, left, seen = 0, 0, 0, 0, 0, 0, 0, {}
  for _, d in pairs(g.list) do
    x1, y1, x2, y2 = math.min(x1, d.x), math.min(y1, d.y), math.max(x2, d.x), math.max(y2, d.y)
    rate, base = rate + d.rate, base + d.base
    if d.e.status == st.working then work = work + 1 now = now + d.rate
    elseif d.e.status == st.waiting_for_space_in_destination then full = full + 1
    else other = other + 1 end
    local r = d.e.prototype.get_mining_drill_radius()
    for _, t in pairs(s.find_entities_filtered{area = {{d.x - r, d.y - r}, {d.x + r, d.y + r}}, name = g.ore}) do
      local k = t.position.x .. "," .. t.position.y
      if not seen[k] then seen[k] = true left = left + t.amount end
    end
  end
  local box = 0
  for _, c in pairs(s.find_entities_filtered{area = {{x1 - 40, y1 - 40}, {x2 + 40, y2 + 40}}, type = {"container", "logistic-container"}, force = "player"}) do box = box + c.get_item_count(g.ore) end
  local n = #g.list
  local why = full * 5 >= n and "掘る量は余っている。足りないなら、ベルト・腕・列車を直す" or work * 10 >= n * 8 and "掘る量が上限。掘削機を足すとふえる。鉱脈に置く所がなければモジュール" or "止まっている掘削機を先に見る（電気など）"
  o[#o + 1] = {g.ore, -rate, string.format("%s (%.0f,%.0f)〜(%.0f,%.0f): 掘削機 %d 台（動く %d・出口待ち %d・ほか %d）、全部動けば 1 分 %.0f 個・今 %.0f 個、残り %.0f 万個（全力で約 %.0f 時間）、近くの箱に %d 個 → %s",
    g.ore, x1, y1, x2, y2, n, work, full, other, rate, now, left / 1e4, left / base / 60, box, why)}
end
table.sort(o, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
for i, l in ipairs(o) do o[i] = l[3] end
rcon.print(#o > 0 and table.concat(o, "\n") or "掘っている所はない")
