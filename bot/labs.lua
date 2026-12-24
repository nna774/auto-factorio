local f = game.forces.player
local t = f.current_research
local labs = game.surfaces[1].find_entities_filtered{type = "lab", force = "player"}
if #labs == 0 then return end
if not t then rcon.print("研究していない。列に足す") return end
local on = 0
for _, l in pairs(labs) do if l.status == defines.entity_status.working then on = on + 1 end end
if on * 2 >= #labs then return end
local st = f.get_item_production_statistics(game.surfaces[1])
local lack = {}
for _, i in pairs(t.research_unit_ingredients) do
  local n = 0
  for _, l in pairs(labs) do if l.get_item_count(i.name) > 0 then n = n + 1 end end
  if n * 2 < #labs then
    lack[#lack + 1] = string.format("%s（持っている研究所 %d 台、直近 10 分に作った数 %d）", i.name, n, st.get_flow_count{name = i.name, category = "input", precision_index = defines.flow_precision_index.ten_minutes, count = true})
  end
end
rcon.print(string.format("研究所 %d / %d 台しか動いていない（研究中: %s）%s", on, #labs, t.name, #lack > 0 and "。足りないパック: " .. table.concat(lack, "、") or ""))
