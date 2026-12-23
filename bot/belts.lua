local item = ITEM
local cells, total = {}, 0
for _, e in pairs(game.surfaces[1].find_entities_filtered{force = "player", type = {"transport-belt", "underground-belt", "splitter"}}) do
  local n = 0
  for i = 1, e.get_max_transport_line_index() do n = n + e.get_transport_line(i).get_item_count(item) end
  if n > 0 then
    total = total + n
    local k = math.floor(e.position.x / 16) .. "," .. math.floor(e.position.y / 16)
    local c = cells[k] or {n = 0, best = 0}
    c.n = c.n + n
    if n > c.best then c.best, c.at = n, e.position end
    cells[k] = c
  end
end
local list = {}
for _, c in pairs(cells) do list[#list + 1] = c end
table.sort(list, function(a, b) return a.n > b.n end)
rcon.print("ベルトの上の " .. item .. " は全部で " .. total .. " 個" .. (total > 0 and "。多い所（16 マス四方ごと。座標は一番のっている升）" or ""))
for i = 1, math.min(10, #list) do rcon.print(string.format("  %d 個 (%g, %g)", list[i].n, list[i].at.x, list[i].at.y)) end
