local surface = game.surfaces[1]
local told = storage.told_carried or {}
storage.told_carried = told
if told[surface.name] and game.tick - told[surface.name] < 36000 then return end
local data = helpers.json_to_table(remote.call("claude", "carried", surface.name))
if data.minutes < 8 then return end
local items, all = {}, {}
for _, f in pairs(data.flows) do
  local it = items[f.item]
  if not it then
    it = {item = f.item, n = 0, ways = {}}
    items[f.item] = it
    all[#all + 1] = it
  end
  it.n = it.n + f.n / data.minutes
  it.ways[#it.ways + 1] = f
end
table.sort(all, function(a, b) return a.n > b.n end)
local function at(text)
  local x, y = text:match("%((%-?[%d.]+), ?(%-?[%d.]+)%)")
  return tonumber(x), tonumber(y)
end
local o = {}
for _, it in ipairs(all) do
  if it.n < 60 or #o == 3 then break end
  table.sort(it.ways, function(a, b) return a.n > b.n end)
  local w = it.ways[1]
  local x1, y1 = at(w.from)
  local x2, y2 = at(w.to)
  local far = x1 and x2 and string.format("、%.0f マス", math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2)) or ""
  o[#o + 1] = string.format("%s 1 分 %.0f 個（一番太いのは %s → %s の %.0f 個%s）", it.item, it.n, w.from, w.to, w.n / data.minutes, far)
end
told[surface.name] = game.tick
if #o > 0 then rcon.print(table.concat(o, "\n  ")) end
