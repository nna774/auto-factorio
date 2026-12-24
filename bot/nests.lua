local x, y, r = XYR
local s = game.surfaces[1]
local f = game.forces.player
local o, units, near = {}, 0, nil
for _, e in pairs(s.find_entities_filtered{force = "enemy", position = {x, y}, radius = r}) do
  local c = {math.floor(e.position.x / 32), math.floor(e.position.y / 32)}
  local d = math.sqrt((e.position.x - x) ^ 2 + (e.position.y - y) ^ 2)
  if e.type == "unit" then
    if f.is_chunk_visible(s, c) then
      units = units + 1
      if not near or d < near[1] then near = {d, e.position} end
    end
  elseif f.is_chunk_charted(s, c) and (e.type == "unit-spawner" or e.type == "turret") then
    o[#o + 1] = {d, string.format("%s (%.0f, %.0f) %.0f マス", e.name, e.position.x, e.position.y, d)}
  end
end
table.sort(o, function(a, b) return a[1] < b[1] end)
rcon.print(string.format("(%g, %g) から %g マス以内: 巣とワーム %d、いま見えている虫 %d 匹%s", x, y, r, #o, units,
  near and string.format("（いちばん近いのは (%.0f, %.0f)、%.0f マス）", near[2].x, near[2].y, near[1]) or ""))
for i = 1, math.min(40, #o) do rcon.print(o[i][2]) end
if #o > 40 then rcon.print("ほか " .. #o - 40) end
