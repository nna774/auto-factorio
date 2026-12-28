local s = game.surfaces[1]
local f = game.forces.player
local red = defines.wire_connector_id.circuit_red
local arms, nodes, done = {}, {}, 0
for _, i in pairs(s.find_entities_filtered{type = "inserter", force = f}) do
  local d = i.drop_target
  if d and d.type == "boiler" then
    local cb = i.get_control_behavior()
    if cb and cb.circuit_enable_disable and cb.circuit_condition.constant == LIMIT and i.get_signal({type = "virtual", name = "signal-A"}, red) > 0 then
      done = done + 1
    else
      arms[#arms + 1] = i
    end
  end
end
if #arms == 0 and done > 0 then rcon.print(helpers.table_to_json{error = "どの腕も、もうつないである"}) return end
if #arms == 0 then rcon.print(helpers.table_to_json{error = "ボイラーに燃料を入れる腕がない"}) return end
local acc, best
for _, a in pairs(s.find_entities_filtered{type = "accumulator", force = f}) do
  for _, i in pairs(arms) do
    local d = (a.position.x - i.position.x) ^ 2 + (a.position.y - i.position.y) ^ 2
    if not best or d < best then acc, best = a, d end
  end
end
if not acc then rcon.print(helpers.table_to_json{error = "蓄電池がない"}) return end
for _, i in pairs(arms) do nodes[#nodes + 1] = {e = i, arm = true} end
for _, p in pairs(s.find_entities_filtered{type = "electric-pole", force = f, position = acc.position, radius = 160}) do nodes[#nodes + 1] = {e = p} end
for _, n in pairs(nodes) do n.x, n.y, n.d = n.e.position.x, n.e.position.y, n.e.prototype.get_max_circuit_wire_distance() end
local root = {e = acc, x = acc.position.x, y = acc.position.y, d = acc.prototype.get_max_circuit_wire_distance(), seen = true, cost = 0}
local open = {root}
while #open > 0 do
  local k = 1
  for i = 2, #open do if open[i].cost < open[k].cost then k = i end end
  local a = table.remove(open, k)
  a.queued, a.done = false, true
  for _, b in pairs(nodes) do
    if not b.done then
      local dx, dy = a.x - b.x, a.y - b.y
      local reach = math.min(a.d, b.d)
      local cost = a.cost + math.sqrt(dx * dx + dy * dy) + 5
      if dx * dx + dy * dy <= reach * reach and (not b.cost or cost < b.cost)
        and a.e.get_wire_connector(red, true).can_wire_reach(b.e.get_wire_connector(red, true)) then
        b.cost, b.from = cost, a
        if not b.queued then b.queued = true open[#open + 1] = b end
      end
    end
  end
end
local wires, far, used = {}, {}, {}
for _, n in pairs(nodes) do
  if n.arm and not n.from then far[#far + 1] = string.format("(%g, %g)", n.x, n.y) end
  local m = n.arm and n or nil
  while m and m.from and not used[m] do
    used[m] = true
    wires[#wires + 1] = m
    m = m.from
  end
end
if #wires == 0 and done > 0 then rcon.print(helpers.table_to_json{error = done .. " 本はもうつないである。残りは線が届かない: " .. table.concat(far, "、")}) return end
local tasks = {{type = "condition", position = {root.x, root.y}, name = acc.name, output = "A"}}
local left, x, y = wires, root.x, root.y
local count = #wires
while #left > 0 do
  local k, kd
  for i, m in pairs(left) do
    local d = (m.x - x) ^ 2 + (m.y - y) ^ 2
    if not kd or d < kd then k, kd = i, d end
  end
  local m = table.remove(left, k)
  x, y = m.x, m.y
  tasks[#tasks + 1] = {type = "wire", position = {m.x, m.y}, name = m.e.name, to = {m.from.x, m.from.y}, to_name = m.from.e.name, optional = true}
  if m.arm then tasks[#tasks + 1] = {type = "condition", position = {m.x, m.y}, name = m.e.name, signal = "A", comparator = "<", constant = LIMIT, optional = true} end
end
rcon.print(helpers.table_to_json{tasks = tasks, arms = #arms, wires = count, acc = {x = root.x, y = root.y}, far = far})
