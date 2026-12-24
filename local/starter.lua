local c, f, s = remote.call("claude", "character"), game.forces.player, game.surfaces[1]
local tasks, inv, lack = {}, {}, {}
local function ng(t) rcon.print("NG " .. t) end
local function add(t) tasks[#tasks + 1] = t end
local function d2(a, b) local x, y = a.x - b.x, a.y - b.y return x * x + y * y end
for _, i in pairs(c.get_main_inventory().get_contents()) do inv[i.name] = (inv[i.name] or 0) + i.count end
local locked
local function use(name, n)
  local have = math.min(inv[name] or 0, n)
  inv[name] = (inv[name] or 0) - have
  n = n - have
  if n <= 0 then return end
  local r, hand = f.recipes[name], false
  if r then for _, k in pairs(r.prototype.categories) do hand = hand or c.prototype.crafting_categories[k] end end
  if not hand then lack[name] = (lack[name] or 0) + n return end
  if not r.enabled then locked = locked or name return end
  local made = r.products[1].amount or 1
  local times = math.ceil(n / made)
  for _, i in pairs(r.ingredients) do use(i.name, i.amount * times) end
  inv[name] = inv[name] + times * made - n
end
local HOW = {["iron-plate"] = "gather iron-plate", ["copper-plate"] = "gather copper-plate", stone = "dig stone", wood = "dig wood", coal = "dig coal か gather coal"}
local function parts(list)
  for _, p in ipairs(list) do
    local make = p[2] - (inv[p[1]] or 0)
    use(p[1], p[2])
    if make > 0 and not lack[p[1]] then add{type = "craft", recipe = p[1], count = math.ceil(make / (f.recipes[p[1]].products[1].amount or 1)), wait = true} end
  end
  if locked then ng(locked .. " はまだ作れない。方針の「作れる物の増え方」を見る") return end
  local o = {}
  for k, n in pairs(lack) do o[#o + 1] = k .. " があと " .. n .. " 個（" .. (HOW[k] or "gather " .. k) .. " で集める）" end
  if #o > 0 then ng("材料が足りない。" .. table.concat(o, "、")) return end
  return true
end
local taken = {}
local function clear(x1, y1, x2, y2, gap)
  for _, t in pairs(taken) do if x1 < t[3] and t[1] < x2 and y1 < t[4] and t[2] < y2 then return false end end
  local area = {{x1 - gap, y1 - gap}, {x2 + gap, y2 + gap}}
  return s.count_entities_filtered{area = area, force = f} == s.count_entities_filtered{area = area, force = f, type = "character"}
end
local function can(name, x, y, dir)
  if s.can_place_entity{name = name, position = {x, y}, direction = dir or 0, force = f, build_check_type = defines.build_check_type.manual} then return true end
  local b = prototypes.entity[name].collision_box
  return s.count_entities_filtered{area = {{x + b.left_top.x, y + b.left_top.y}, {x + b.right_bottom.x, y + b.right_bottom.y}}, type = "character"} > 0
    and s.can_place_entity{name = name, position = {x, y}, direction = dir or 0, force = f, build_check_type = defines.build_check_type.script}
end
local function seen(p) return f.is_chunk_charted(s, {math.floor(p.x / 32), math.floor(p.y / 32)}) end
local function nearest(list, from)
  local best, bd
  for i, e in pairs(list) do local d = d2(e.position, from) if not bd or d < bd then best, bd = i, d end end
  return best
end
local function route(list, max)
  local at, o = c.position, {}
  while #o < max and next(list) do
    local i = nearest(list, at)
    o[#o + 1] = list[i] at = list[i].position list[i] = nil
  end
  return o
end
local function fuel(x, y, n) add{type = "insert", item = "coal", count = n, position = {x, y}} end
local note
local ORE = {["iron-ore"] = "stone-furnace", ["copper-ore"] = "stone-furnace", coal = "wooden-chest", stone = "wooden-chest"}
local RES = {["iron-ore"] = true, ["copper-ore"] = true, coal = true, stone = true}

if VERB == "dig" then
  if ITEM == "wood" then
    local t = {}
    for _, e in pairs(s.find_entities_filtered{type = "tree", position = c.position, radius = 120}) do if seen(e.position) and (e.prototype.mineable_properties.products or {})[1] then t[#t + 1] = e end end
    for _, e in ipairs(route(t, math.min(10, math.ceil(N / 4)))) do add{type = "mine", name = e.name, position = {e.position.x, e.position.y}} end
    if #tasks == 0 then return ng("近くに木がない") end
  elseif ITEM == "iron-ore" or ITEM == "copper-ore" then return ng("鉱石を手で掘っても、焼かないと板にならない。drill " .. ITEM .. " で採掘機とかまどを増やす（鉄の板 9、石 10、石炭 4）")
  elseif RES[ITEM] then
    local t = {}
    for _, e in pairs(s.find_entities_filtered{name = ITEM}) do
      if seen(e.position) and clear(e.position.x, e.position.y, e.position.x, e.position.y, 1.5) then t[#t + 1] = e end
    end
    local i = nearest(t, c.position)
    if not i then return ng(ITEM .. " の鉱床が見つかっていない") end
    add{type = "mine", name = ITEM, position = {t[i].position.x, t[i].position.y}, count = math.min(N, 50)}
  else return ng("dig で掘れるのは wood coal stone。板は drill で作る") end

elseif VERB == "gather" then
  local t, total = {}, 0
  for _, e in pairs(s.find_entities_filtered{force = f, type = {"furnace", "container", "assembling-machine"}}) do
    local v = e.get_output_inventory()
    if v and v.get_item_count(ITEM) > 0 then t[#t + 1] = e total = total + v.get_item_count(ITEM) end
  end
  if total == 0 then return ng(ITEM .. " はどのかまど・箱・組立機にもまだ無い。wait で待つか、refuel で燃料を足すか、作る所を増やす") end
  for _, e in ipairs(route(t, 12)) do add{type = "take", item = ITEM, position = {e.position.x, e.position.y}} end

elseif VERB == "refuel" then
  local t = {}
  for _, e in pairs(s.find_entities_filtered{force = f, type = {"furnace", "mining-drill", "boiler"}}) do
    local v = e.burner and e.get_fuel_inventory()
    if v and v.get_item_count() < 4 then t[#t + 1] = e end
  end
  if #t == 0 then return ng("燃料はどこも足りている。refuel は要らない") end
  local coal = inv.coal or 0
  if coal < 4 then return ng("石炭が手持ちに " .. coal .. " 個しかない。先に dig coal 40 か gather coal") end
  local need = #t
  local each = math.max(3, math.min(12, math.floor(coal / #t)))
  for _, e in ipairs(route(t, 16)) do
    if coal >= 3 then fuel(e.position.x, e.position.y, math.min(each, coal)) coal = coal - each end
  end
  note = "燃料の少ない設備 " .. need .. " 台のうち " .. #tasks .. " 台に石炭を入れる"

elseif VERB == "feed" then
  local labs = s.find_entities_filtered{force = f, type = "lab"}
  if #labs == 0 then return ng("研究所がない。先に lab で建てる") end
  local q = f.current_research
  if not q then local k = f.technologies
    local nx = not k["automation"].researched and "automation" or not k["logistics"].researched and "logistics" or "electric-mining-drill"
    return ng("積んだ研究は" .. (k["automation"].researched and "全部終わった！次は" or "まだない。先に") .. " research " .. nx .. (k["automation"].researched and "。自動化は研究済みなので、workshop も使える" or "")) end
  local pack, inside = "automation-science-pack", 0
  for _, l in pairs(labs) do inside = inside + l.get_item_count(pack) end
  local want = math.ceil(q.research_unit_count * (1 - f.research_progress)) - inside
  if want <= 0 then return ng("研究所には、研究が終わるまでの分がもう入っている。待つ間に板や石炭を集める") end
  local have = c.get_item_count(pack)
  local make = f.recipes[pack].enabled and math.min(want - have, c.get_craftable_count(pack)) or 0
  if make > 0 then add{type = "craft", recipe = pack, count = make, wait = true} have = have + make end
  if have == 0 then return ng("赤い研究パックも材料もない。1 個に鉄の板 2 と銅の板 1 が要る。gather iron-plate と gather copper-plate で集める。あと " .. want .. " 個") end
  if have > want then have = want end
  for i, l in ipairs(labs) do
    local n = math.floor(have / #labs) + (i <= have % #labs and 1 or 0)
    if n > 0 then add{type = "insert", item = pack, count = n, position = {l.position.x, l.position.y}} end
  end
  note = "赤い研究パックを " .. have .. " 個入れた。この研究にはあと " .. want - have .. " 個"

elseif VERB == "drill" then
  local out = ORE[ITEM]
  if not out then return ng("drill で掘れるのは iron-ore copper-ore coal stone") end
  if (inv.coal or 0) < 4 then return ng("燃料の石炭が手持ちに 4 個は要る。先に dig coal 20") end
  local coal = math.min(10, inv.coal)
  if not parts{{"burner-mining-drill", 1}, {out, 1}} then return end
  local from = {x = 0, y = 0}
  local best
  for _, e in pairs(s.find_entities_filtered{name = ITEM}) do
    local x, y = math.floor(e.position.x), math.floor(e.position.y)
    local d = d2({x = x, y = y}, from)
    if (not best or d < best.d) and seen(e.position)
      and s.count_entities_filtered{area = {{x - 0.9, y - 0.9}, {x + 0.9, y + 0.9}}, name = ITEM} >= 4
      and s.count_entities_filtered{area = {{x - 0.9, y - 0.9}, {x + 0.9, y + 0.9}}, type = "resource"} == s.count_entities_filtered{area = {{x - 0.9, y - 0.9}, {x + 0.9, y + 0.9}}, name = ITEM}
      and clear(x - 1, y - 1, x + 3, y + 1, 0.9) and can("burner-mining-drill", x, y, 4)
      and (out == "stone-furnace" and can(out, x + 2, y) or out ~= "stone-furnace" and can(out, x + 1.5, y - 0.5)) then best = {d = d, x = x, y = y} end
  end
  if not best then return ng(ITEM .. " の鉱床に空きがない") end
  local x, y = best.x, best.y
  local ox, oy = x + 2, y
  if out ~= "stone-furnace" then ox, oy = x + 1.5, y - 0.5 end
  add{type = "place", name = "burner-mining-drill", position = {x, y}, direction = "east"}
  add{type = "place", name = out, position = {ox, oy}}
  if out == "stone-furnace" then fuel(x, y, math.floor(coal / 2)) fuel(ox, oy, math.floor(coal / 2)) else fuel(x, y, math.min(5, coal)) end
  note = ITEM .. " の採掘機 (" .. x .. ", " .. y .. ") と、できた物がたまる" .. (out == "stone-furnace" and "かまど" or "箱") .. " (" .. ox .. ", " .. oy .. ")"

elseif VERB == "power" then
  local gen = s.count_entities_filtered{force = f, name = "steam-engine"}
  if gen > 0 and f.get_entity_count("assembling-machine-1") < 3 * gen then return ng("発電所はもう建っていて、電気は足りている") end
  local DV = {[0] = {0, -1}, [4] = {1, 0}, [8] = {0, 1}, [12] = {-1, 0}}
  local function turn(x, y, dir) if dir == 4 then return -y, x elseif dir == 8 then return -x, -y elseif dir == 12 then return y, -x end return x, y end
  local NAME = {[0] = "north", [4] = "east", [8] = "south", [12] = "west"}
  local water = {}
  for _, t in pairs(s.find_tiles_filtered{name = {"water", "deepwater"}, position = {0, 0}, radius = 200}) do
    local p = {x = t.position.x + 0.5, y = t.position.y + 0.5}
    if seen(p) then for _, v in pairs(DV) do
      if not s.get_tile(t.position.x + v[1], t.position.y + v[2]).collides_with("water_tile") then water[#water + 1] = {p = p, d = d2(p, {x = 0, y = 0})} break end
    end end
  end
  table.sort(water, function(a, b) return a.d < b.d end)
  local plan
  local function box(x, y, w, h, dir) if dir == 4 or dir == 12 then w, h = h, w end return {x - w / 2, y - h / 2, x + w / 2, y + h / 2} end
  local function hit(a, b) return a[1] < b[3] - 0.01 and b[1] < a[3] - 0.01 and a[2] < b[4] - 0.01 and b[2] < a[4] - 0.01 end
  for i = 1, math.min(#water, 400) do
    for pd, v in pairs(DV) do
      for shift = 0, 1 do
        local px, py = water[i].p.x - v[1] * shift, water[i].p.y - v[2] * shift
        if not plan and can("offshore-pump", px, py, pd) and clear(px - 0.5, py - 0.5, px + 0.5, py + 0.5, 0) then
          for k = 1, 8 do
            local wx, wy = px - v[1] * k, py - v[2] * k
            if not can("pipe", wx, wy) then break end
            for bd in pairs(DV) do for side = -2, 2, 4 do
              if not plan then
                local tx, ty = turn(side, 0.5, bd)
                local bx, by = wx - tx, wy - ty
                local ex, ey = turn(0, -3.5, bd)
                ex, ey = bx + ex, by + ey
                local ed = (bd == 0 or bd == 8) and 0 or 4
                local bb, eb, lane = box(bx, by, 3, 2, bd), box(ex, ey, 3, 5, ed), {math.min(px, wx) - 0.5, math.min(py, wy) - 0.5, math.max(px, wx) + 0.5, math.max(py, wy) + 0.5}
                if not hit(bb, lane) and not hit(eb, lane) and can("boiler", bx, by, bd) and can("steam-engine", ex, ey, ed) and clear(bb[1], bb[2], bb[3], bb[4], 0.9) and clear(eb[1], eb[2], eb[3], eb[4], 0.9) then
                  for _, o in pairs{{2, 0}, {-2, 0}, {0, 3}, {0, -3}, {3, 0}, {-3, 0}, {0, 2}, {0, -2}} do
                    local qx, qy = ex + o[1], ey + o[2]
                    local qb = {qx - 0.5, qy - 0.5, qx + 0.5, qy + 0.5}
                    if not plan and not hit(qb, eb) and not hit(qb, bb) and not hit(qb, lane) and can("small-electric-pole", qx, qy) then
                      plan = {px = px, py = py, pd = pd, k = k, v = v, bx = bx, by = by, bd = bd, ex = ex, ey = ey, ed = ed, qx = qx, qy = qy}
                    end
                  end
                end
              end
            end end
          end
        end
      end
    end
    if plan then break end
  end
  if not plan then return ng("発電所を置ける岸が見つからない") end
  local p = plan
  if (inv.coal or 0) < 5 then return ng("ボイラーに入れる石炭が 5 個は要る。先に dig coal 20 か gather coal") end
  local coal = math.min(20, inv.coal)
  if not parts{{"offshore-pump", 1}, {"boiler", 1}, {"steam-engine", 1}, {"small-electric-pole", 1}, {"pipe", p.k}} then return end
  add{type = "place", name = "offshore-pump", position = {p.px, p.py}, direction = NAME[p.pd]}
  for k = 1, p.k do add{type = "place", name = "pipe", position = {p.px - p.v[1] * k, p.py - p.v[2] * k}} end
  add{type = "place", name = "boiler", position = {p.bx, p.by}, direction = NAME[p.bd]}
  add{type = "place", name = "steam-engine", position = {p.ex, p.ey}, direction = NAME[p.ed]}
  add{type = "place", name = "small-electric-pole", position = {p.qx, p.qy}}
  fuel(p.bx, p.by, coal)
  note = "発電所: ボイラー (" .. p.bx .. ", " .. p.by .. ")、蒸気機関 (" .. p.ex .. ", " .. p.ey .. ")"

elseif VERB == "lab" or VERB == "workshop" then
  local lab = VERB == "lab"
  local r = not lab and prototypes.recipe[ITEM]
  if not lab and not r then return ng(ITEM .. " という品はない") end
  if not lab and not f.recipes[ITEM].enabled then return ng(ITEM .. " はまだ研究で解けていない") end
  local machine = lab and "lab" or "assembling-machine-1"
  if not f.recipes[machine].enabled then return ng(lab and "研究所はまだ作れない。鉄の板を 50 枚、銅の板を 10 枚まで作ると作れるようになる" or "組立機はまだ作れない。research automation で研究を積み、研究所に赤い研究パックを 10 個入れる") end
  if r then
    local ok
    for _, k in pairs(r.categories) do ok = ok or prototypes.entity[machine].crafting_categories[k] end
    if not ok then return ng(ITEM .. " は組立機では作れない。鉄の板と銅の板は drill で作る") end
    for _, i in pairs(r.ingredients) do if i.type == "fluid" then return ng(ITEM .. " には液体が要るので作れない") end end
  end
  local auto = f.technologies["automation"]
  if lab and not auto.researched and s.count_entities_filtered{force = f, type = "lab"} > 0 then return ng("研究所はもう建っている。次は研究パックを craft して feed する") end
  local poles = s.find_entities_filtered{force = f, type = "electric-pole"}
  if #poles == 0 or s.count_entities_filtered{force = f, name = "steam-engine"} == 0 then return ng("電気がない。先に power で発電所を建てる") end
  local h = lab and 1.5 or 3.5
  local best
  local base = poles[nearest(poles, c.position)].position
  for dx = -30, 30 do for dy = -30, 30 do
    local d = dx * dx + dy * dy
    if d > 16 and (not best or d < best.d) then
      local x, y = math.floor(base.x) + dx + 0.5, math.floor(base.y) + dy + 0.5
      if clear(x - 1.5, y - h, x + 2.5, y + h, 0.9) and can(machine, x, y) and can("small-electric-pole", x + 2, y)
        and s.count_entities_filtered{area = {{x - 1.5, y - h}, {x + 2.5, y + h}}, type = "resource"} == 0
        and (lab or can("wooden-chest", x, y - 3) and can("inserter", x, y - 2) and can("inserter", x, y + 2) and can("wooden-chest", x, y + 3)) then best = {d = d, x = x, y = y} end
    end
  end end
  if not best then return ng("電柱の近くに空き地がない") end
  local x, y = best.x, best.y
  local goal, line = {x = x + 2, y = y}, {}
  local at = poles[nearest(poles, goal)].position
  taken[1] = {x - 1.5, y - h, x + 1.5, y + h}
  while d2(at, goal) > 50 and #line < 12 do
    local hop
    for dx = -7, 7 do for dy = -7, 7 do
      local p = {x = at.x + dx, y = at.y + dy}
      local d = d2(p, goal)
      if dx * dx + dy * dy <= 50 and d < d2(at, goal) and (not hop or d < hop.d) and clear(p.x - 0.5, p.y - 0.5, p.x + 0.5, p.y + 0.5, 0) and can("small-electric-pole", p.x, p.y) then hop = {d = d, p = p} end
    end end
    if not hop then return ng("電柱をつなげない") end
    line[#line + 1] = hop.p at = hop.p
  end
  line[#line + 1] = goal
  local list = {{machine, 1}, {"small-electric-pole", #line}}
  if not lab then list[3] = {"inserter", 2} list[4] = {"wooden-chest", 2} end
  if not parts(list) then return end
  for _, p in ipairs(line) do add{type = "place", name = "small-electric-pole", position = {p.x, p.y}} end
  add{type = "place", name = machine, position = {x, y}}
  if lab then note = "研究所 (" .. x .. ", " .. y .. ")。feed で研究パックを入れる"
  else
    add{type = "recipe", position = {x, y}, recipe = ITEM}
    add{type = "place", name = "wooden-chest", position = {x, y - 3}}
    add{type = "place", name = "inserter", position = {x, y - 2}, direction = "north"}
    add{type = "place", name = "inserter", position = {x, y + 2}, direction = "north"}
    add{type = "place", name = "wooden-chest", position = {x, y + 3}}
    local names = {}
    for _, i in pairs(r.ingredients) do names[#names + 1] = i.name if (inv[i.name] or 0) > 0 then add{type = "insert", item = i.name, count = math.min(inv[i.name], i.amount * N), position = {x, y - 3}} end end
    note = ITEM .. " の組立機 (" .. x .. ", " .. y .. ")、材料の箱 (" .. x .. ", " .. y - 3 .. ") に " .. table.concat(names, " と ") .. " を insert、できた物の箱 (" .. x .. ", " .. y + 3 .. ")"
  end
end
rcon.print(helpers.table_to_json{tasks = tasks, note = note})
