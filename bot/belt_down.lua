local s = game.surfaces[1]
local q = helpers.json_to_table(ARGS)
local TYPES = {"transport-belt", "underground-belt", "splitter"}
local DIR = {[0] = "北", [4] = "東", [8] = "南", [12] = "西"}
local out, seen, todo, n = {}, {}, {}, 0
local first = s.find_entities_filtered{type = TYPES, position = {q.x, q.y}, radius = 0.6, force = "player", limit = 1}[1]
if not first then rcon.print("そこにベルトがない") return end
local function carries(e)
  local r = {}
  for l = 1, 2 do
    local t = {}
    for _, k in pairs(e.get_transport_line(l).get_contents()) do t[#t + 1] = k.name .. "×" .. k.count end
    r[l] = (l == 1 and "左 " or "右 ") .. (#t > 0 and table.concat(t, "+") or "空")
  end
  return table.concat(r, "、")
end
local function say(b, e, what) out[#out + 1] = string.format("%s(%g, %g) %s %s｜%s", b, e.position.x, e.position.y, DIR[e.direction] or "", what, e.type == "splitter" and "" or carries(e)) end
todo[1] = {first, "本線 "}
local names = 0
while #todo > 0 and #out < 60 do
  local e, b = todo[1][1], todo[1][2]
  table.remove(todo, 1)
  local last, start = nil, true
  while e and #out < 60 do
    if seen[e.unit_number] then say(b, e, "ここで、もう見た道に合流") break end
    seen[e.unit_number] = true n = n + 1
    local nexts = e.type == "underground-belt" and e.belt_to_ground_type == "input" and {e.underground_belt_neighbour} or e.belt_neighbours.outputs
    if e.type == "splitter" then
      local pr = e.splitter_output_priority ~= "none" and "優先 " .. (e.splitter_output_priority == "left" and "左" or "右") or "優先なし"
      local f = e.splitter_filter and "、絞り込み " .. (type(e.splitter_filter.name) == "string" and e.splitter_filter.name or e.splitter_filter.name.name) or ""
      say(b, e, "分配器（" .. pr .. f .. "、出口 " .. #nexts .. "）")
    elseif start or e.direction ~= last then
      say(b, e, start and "はじめ" or "曲がる")
    end
    start, last = false, e.direction
    if #nexts == 0 then say(b, e, "終わり") end
    for i = 2, #nexts do names = names + 1 out[#out + 1] = "  枝" .. names .. " は (" .. nexts[i].position.x .. ", " .. nexts[i].position.y .. ") から" todo[#todo + 1] = {nexts[i], "枝" .. names .. " "} end
    e = nexts[1]
  end
end
rcon.print("ベルト " .. n .. " 個をたどった" .. (#out >= 60 and "（長いので途中まで。続きは終わりの位置から）" or ""))
rcon.print(table.concat(out, "\n"))
