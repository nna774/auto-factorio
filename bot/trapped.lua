local c = remote.call("claude", "character")
if not c or c.vehicle then return end
local s = c.surface
local far, step = 10, 0.5
local x0, y0 = math.floor(c.position.x / step + 0.5) * step, math.floor(c.position.y / step + 0.5) * step
local gates = {}
for _, g in pairs(s.find_entities_filtered{type = "gate", position = c.position, radius = far + 2, force = c.force}) do
  gates[math.floor(g.position.x) .. "," .. math.floor(g.position.y)] = true
end
local function open(x, y)
  return gates[math.floor(x) .. "," .. math.floor(y)] or s.can_place_entity{name = "character", position = {x, y}, force = c.force}
end
local seen, todo, i = {}, {{x0, y0}}, 1
seen[x0 .. "," .. y0] = true
while todo[i] do
  local x, y = todo[i][1], todo[i][2]
  if math.abs(x - x0) >= far or math.abs(y - y0) >= far then return end
  for _, d in ipairs{{step, 0}, {-step, 0}, {0, step}, {0, -step}} do
    local nx, ny = x + d[1], y + d[2]
    local k = nx .. "," .. ny
    if not seen[k] then
      seen[k] = true
      if open(nx, ny) then todo[#todo + 1] = {nx, ny} end
    end
  end
  i = i + 1
end
rcon.print(string.format("【閉じ込められている】(%.1f, %.1f) から外へ出る道がない。今置いた物のどれかを mine で外し、外へ walk してから置き直す", c.position.x, c.position.y))
