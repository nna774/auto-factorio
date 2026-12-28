local want = helpers.json_to_table(NAMES)
local surface = game.surfaces[1]
local data = helpers.json_to_table(remote.call("claude", "carried", surface.name))
if data.minutes < 0.5 then
  rcon.print("まだ数えていない。ゲームの中で 1 分ほど進めてから見る")
  return
end
local items, all = {}, {}
for _, f in pairs(data.flows) do
  local it = items[f.item]
  if not it then
    it = { item = f.item, n = 0, ways = {} }
    items[f.item] = it
    all[#all + 1] = it
  end
  it.n = it.n + f.n
  it.ways[#it.ways + 1] = f
end
table.sort(all, function(a, b) return a.n > b.n end)
local stats = game.forces.player.get_item_production_statistics(surface)
local function made(name)
  return stats.get_flow_count { name = name, category = "input", precision_index = defines.flow_precision_index.ten_minutes }
end
local pick
if next(want) then
  pick = {}
  for _, n in pairs(want) do pick[n] = true end
end
rcon.print(string.format("物流ロボットが運んだ数（直近 %.0f 分の平均、1 分あたり。太い順）", data.minutes))
local shown = 0
for _, it in pairs(all) do
  local rate = it.n / data.minutes
  if pick and pick[it.item] or not pick and shown < 12 and rate >= 5 then
    shown = shown + 1
    local m = made(it.item)
    rcon.print(string.format("%s %.0f 個（作る数 %.0f の %s）", it.item, rate, m, m > 0 and string.format("%.0f%%", 100 * rate / m) or "—"))
    table.sort(it.ways, function(a, b) return a.n > b.n end)
    for i, w in ipairs(it.ways) do
      if i > (pick and 12 or 4) then break end
      rcon.print(string.format("  %s → %s  %.0f 個", w.from, w.to, w.n / data.minutes))
    end
  end
end
if shown == 0 then rcon.print("目立って運んでいる物はない") end
