local all = ALL
local f = game.forces.player
local function endless(t) return t.prototype.max_level > 1000 end
local labs = game.surfaces[1].find_entities_filtered{type = "lab", force = f}
local boxes = game.surfaces[1].find_entities_filtered{type = {"container", "logistic-container", "cargo-landing-pad"}, force = f}
local stats = f.get_item_production_statistics(game.surfaces[1])
local have, flow = {}, {}
local function look(n)
  if have[n] then return end
  local c = 0
  for _, l in pairs(labs) do c = c + l.get_item_count(n) end
  for _, b in pairs(boxes) do c = c + b.get_item_count(n) end
  have[n] = c
  flow[n] = stats.get_flow_count{name = n, category = "input", precision_index = defines.flow_precision_index.ten_minutes}
end
local ready, short, forever = {}, {}, {}
for n, t in pairs(f.technologies) do
  local ok = t.enabled and not t.researched and not t.prototype.research_trigger
  for _, q in pairs(t.prerequisites) do ok = ok and q.researched end
  if ok then
    local ing, lack = {}, {}
    local left = t.research_unit_count * (1 - (f.current_research == t and f.research_progress or t.saved_progress))
    for _, i in pairs(t.research_unit_ingredients) do
      look(i.name)
      local p = i.name:gsub("%-science%-pack", "")
      ing[#ing + 1] = p
      if flow[i.name] < 1 and have[i.name] < left * i.amount then lack[#lack + 1] = string.format("%s %d/%d", p, have[i.name], math.ceil(left * i.amount)) end
    end
    local line = string.format("%s x%d (%s)", n, t.research_unit_count, table.concat(ing, "+"))
    if endless(t) then forever[#forever + 1] = line
    elseif #lack == 0 then ready[#ready + 1] = line
    else short[#short + 1] = line .. " 足りない: " .. table.concat(lack, "、") end
  end
end
local function show(title, o)
  table.sort(o)
  if #o > 0 then rcon.print(title .. ":\n  " .. table.concat(o, "\n  ")) end
end
if all then
  show("終わりのある研究（今のパックで進む）", ready)
  show("終わりのある研究（今は作っておらず、ためた分も足りないパックがある。今ある数/要る数。満杯で休んでいる機械は、使い始めれば動く）", short)
  show("無限の研究（ほかに進む物がない時だけ）", forever)
elseif f.current_research and endless(f.current_research) and #ready + #short > 0 then
  rcon.print(#ready > 0 and "列の頭が無限の研究。終わりのある研究のうち " .. #ready .. " 個は今のパックで進むので、先にする（research --available）"
    or "無限の研究でつないでいる。終わりのある研究 " .. #short .. " 個がパック待ち。足りないパックは research --available")
end
