local f = game.forces.player
local want = NAME
local names, states = {}, {}
for k, v in pairs(defines.entity_status) do names[v] = k end
for k, v in pairs(defines.space_platform_state) do states[v] = k end
local found = 0
for _, pf in pairs(f.platforms) do
  if want == "" or pf.name == want then
    found = found + 1
    local o = {}
    o[#o + 1] = string.format("%s: %s、場所 %s%s", pf.name, states[pf.state] or pf.state, pf.space_location and pf.space_location.name or "移動中",
      pf.speed ~= 0 and string.format("、速さ %.1f", pf.speed) or "")
    local s, hub = pf.surface, pf.hub
    if not (s and hub) then
      o[#o + 1] = "本体はまだない（スターターパックを待っている）"
    else
      local x1, y1, x2, y2, n = 1e9, 1e9, -1e9, -1e9, 0
      for _, t in pairs(s.find_tiles_filtered{name = "space-platform-foundation"}) do
        local p = t.position
        x1, x2, y1, y2, n = math.min(x1, p.x), math.max(x2, p.x), math.min(y1, p.y), math.max(y2, p.y), n + 1
      end
      o[#o + 1] = string.format("足場 %d 枚（x=%d〜%d・y=%d〜%d のマス）、本体は (0, 0) の 8×8", n, x1, x2, y1, y2)
      local th = {}
      for _, e in pairs(s.find_entities_filtered{type = "thruster", force = f}) do
        local fl = {}
        for k, v in pairs(e.get_fluid_contents()) do fl[#fl + 1] = k .. string.format(" %.0f", v) end
        th[#th + 1] = string.format("(%g, %g) %s", e.position.x, e.position.y, #fl > 0 and table.concat(fl, "・") or "燃料なし")
      end
      if #th > 0 then o[#o + 1] = "推進機: " .. table.concat(th, "、") end
      if #th > 0 and pf.space_location then
        for _, l in pairs(prototypes.space_location) do
          if l.name ~= pf.space_location.name and f.is_space_location_unlocked(l.name) then
            local need, have = remote.call("claude", "trip", pf.name, l.name)
            if need then
              local function row(ja, k) return string.format("%s %.0f/%d%s", ja, have[k], need[k], have[k] < need[k] and "【足りない】" or "") end
              o[#o + 1] = string.format("%s まで（航路の長さ %d、%s）の 今/要る: %s・%s・%s・%s・氷 %d（燃料と酸化剤は、中身と材料を足した数）%s", l.name, need.length,
                need.flown > 0 and "目安と、この船が最近 " .. need.flown .. " 回飛んで減った数の多い方" or "飛んだ記録がないので、ヴルカヌスまでの実績を長さで伸ばした",
                row("弾", "ammo"), row("キット", "kits"), row("燃料", "fuel"), row("酸化剤", "oxidizer"), hub.get_item_count("ice"),
                #need.rocks > 0 and "。【まだ飛んだことのない石が出る: " .. table.concat(need.rocks, "、") .. "。今の守りで壊せるかを先に調べる】" or "")
            end
          end
        end
      end
      local _, load = remote.call("claude", "trip", pf.name, "nauvis")
      if load and load.idle_ammo ~= "" then o[#o + 1] = "【積んであるのに、どの腕もタレットへ渡さない弾: " .. load.idle_ammo .. "】腕のフィルターを替えるまで、撃てる弾に数えない" end
      local sched = pf.schedule
      if sched and #sched.records > 1 then
        local sent, makes = {}, {}
        for _, sec in pairs(hub.get_logistic_point(defines.logistic_member_index.space_platform_hub_requester).sections) do
          for _, v in pairs(sec.filters) do
            if v.value and (v.min or 0) > 0 and (not v.import_from or pf.space_location and v.import_from.name == pf.space_location.name) then sent[v.value.name] = true end
          end
        end
        for _, e in pairs(s.find_entities_filtered{type = "assembling-machine", force = f}) do
          local rc = e.get_recipe()
          for _, x in pairs(rc and rc.products or {}) do makes[x.name] = rc.ingredients end
        end
        local function comes(name)
          if sent[name] then return true end
          for _, x in pairs(makes[name] or {}) do if x.type == "item" and not sent[x.name] then return false end end
          return makes[name] ~= nil and not name:find("^iron%-ore$") and not name:find("^carbon$") and not name:find("^ice$")
        end
        local legs, lack, later = {}, {}, {}
        for i, rec in ipairs(sched.records) do
          legs[i] = rec.station
          if i == sched.current and pf.space_location and pf.space_location.name == rec.station then
            for _, w in pairs(rec.wait_conditions or {}) do
              local q = w.type == "item_count" and w.condition
              if q and q.first_signal then
                local n = hub.get_item_count(q.first_signal.name)
                local ok = q.comparator == "=" and n == q.constant or q.comparator ~= "=" and n >= q.constant
                if not ok then lack[#lack + 1] = string.format("%s %d/%d%s", q.first_signal.name, n, q.constant,
                  q.comparator ~= "=" and not comes(q.first_signal.name) and "【この星から取り寄せる注文がない】" or "") end
              end
            end
          elseif i ~= sched.current then
            local o2 = {}
            for _, w in pairs(rec.wait_conditions or {}) do
              local q = w.type == "item_count" and w.condition
              if q and q.first_signal and q.comparator ~= "=" then o2[#o2 + 1] = string.format("%s %d/%d", q.first_signal.name, hub.get_item_count(q.first_signal.name), q.constant) end
            end
            later[#later + 1] = rec.station .. " を出る時: " .. table.concat(o2, "、")
          end
        end
        o[#o + 1] = "自動便: " .. table.concat(legs, " → ") .. " の繰り返し" .. (#lack > 0 and "。出発を待っている（今/要る。0 と出た物は降ろし終わり待ち）: " .. table.concat(lack, "、") or "")
        if #later > 0 then o[#o + 1] = "その先で要る物（今/要る。飛ぶ間に減るので、今足りていても、減った分をその星で取り寄せられるかを見る）: " .. table.concat(later, " ／ ") end
      end
      if pf.space_connection then o[#o + 1] = string.format("航路 %s の %.0f%%", pf.space_connection.name, pf.distance * 100) end
      local st, flow = f.get_item_production_statistics(s), {}
      local function n10(n, cat) return st.get_flow_count{name = n, category = cat, precision_index = defines.flow_precision_index.ten_minutes, count = true} end
      local items = {}
      for n in pairs(st.input_counts) do items[n] = true end
      for n in pairs(st.output_counts) do items[n] = true end
      for n in pairs(items) do
        local a, b = n10(n, "input"), n10(n, "output")
        if a + b >= 1 then flow[#flow + 1] = string.format("%s %.0f/%.0f", n, a, b) end
      end
      table.sort(flow)
      if #flow > 0 then o[#o + 1] = "直近 10 分の 作った/使った: " .. table.concat(flow, "、") end
      local guns, shots, low = 0, 0, 9999
      for _, e in pairs(s.find_entities_filtered{type = "ammo-turret", force = f}) do
        local k = 0
        for _, x in pairs(e.get_inventory(defines.inventory.turret_ammo).get_contents()) do k = k + x.count end
        guns, shots, low = guns + 1, shots + k, math.min(low, k)
      end
      local made = n10("firearm-magazine", "input") + n10("piercing-rounds-magazine", "input")
      local used = n10("firearm-magazine", "output") + n10("piercing-rounds-magazine", "output")
      local mags = shots + hub.get_item_count("firearm-magazine") + hub.get_item_count("piercing-rounds-magazine")
      if used > made then o[#o + 1] = string.format("弾の減り: 直近 10 分で 作る %.0f・使う %.0f。このままだと約 %.0f 分で切れる", made, used, mags / (used - made) * 10) end
      if guns > 0 then o[#o + 1] = string.format("守り: 弾を撃つタレット %d 台に弾倉 %d 個（一番少ない台で %d 個）、本体に %d 個。リペアキット %d 個", guns, shots, low, hub.get_item_count("firearm-magazine") + hub.get_item_count("piercing-rounds-magazine"), hub.get_item_count("repair-pack")) end
      local hurt = {}
      for _, e in pairs(s.find_entities_filtered{force = f}) do
        if e.health and e.get_health_ratio() < 1 then hurt[#hurt + 1] = string.format("%s (%g, %g) %.0f/%.0f", e.name, e.position.x, e.position.y, e.health, e.max_health) end
      end
      if #hurt > 0 then o[#o + 1] = string.format("傷んだ設備 %d 個: %s", #hurt, table.concat(hurt, "、", 1, math.min(8, #hurt))) end
      local have = {}
      local c = {}
      for _, it in pairs(hub.get_inventory(defines.inventory.hub_main).get_contents()) do
        have[it.name] = (have[it.name] or 0) + it.count
        c[#c + 1] = it.name .. "×" .. it.count
      end
      local inv, spilled = hub.get_inventory(defines.inventory.hub_main), 0
      for _, e in pairs(s.find_entities_filtered{type = "item-entity"}) do spilled = spilled + e.stack.count end
      local free = inv.count_empty_stacks()
      o[#o + 1] = string.format("本体の体力 %d/%d、荷物の空き %d / %d 枠%s%s", hub.health, hub.max_health, free, #inv,
        free <= 5 and "【もうすぐ満杯。満杯だと破砕機が止まり、届いた荷物もこぼれる。使わないかけらは 1 枠に 1 個ずつたまる】" or "",
        spilled > 0 and "、床にこぼれた物 " .. spilled .. " 個（枠が空けば本体が拾う）" or "")
      local trash = {}
      for _, x in pairs(hub.get_inventory(defines.inventory.hub_trash).get_contents()) do trash[#trash + 1] = x.name .. "×" .. x.count end
      if #trash > 0 then o[#o + 1] = "【捨てる欄に " .. table.concat(trash, "、") .. " が残っている。残っている間は出発しない。hub_untrash で荷物へ戻す】" end
      local asks = {}
      for _, sec in pairs(hub.get_logistic_point(defines.logistic_member_index.space_platform_hub_requester).sections) do
        if sec.is_manual then
          for i = 1, sec.filters_count do
            local v = sec.get_slot(i)
            if v.value then asks[#asks + 1] = string.format("%s %d/%d（%s、%s）", v.value.name, hub.get_item_count(v.value.name), v.min or 0,
              v.import_from and v.import_from.name .. " から" or "どの星からも",
              v.minimum_delivery_count and v.minimum_delivery_count .. " 個から積む" or "1 便ぶんから積む")
              local left = (v.min or 0) - hub.get_item_count(v.value.name)
              local least = v.minimum_delivery_count or math.floor(1000000 / prototypes.item[v.value.name].weight)
              if left > 0 and left < least then asks[#asks] = asks[#asks] .. string.format("【足りないのは %d 個で、積み始める %d 個より少ない。このままでは積まれない。急ぐなら lot を小さくする】", left, least) end
            end
          end
        end
      end
      if #asks > 0 then o[#o + 1] = "取り寄せの注文（今ある数/ほしい数）: " .. table.concat(asks, "、") end
      local below = pf.space_location and game.planets[pf.space_location.name] and game.planets[pf.space_location.name].surface
      local silo_states = {}
      for k, v in pairs(defines.rocket_silo_status) do silo_states[v] = k end
      for _, e in pairs(below and below.find_entities_filtered{type = "rocket-silo", force = f} or {}) do
        local cargo, unit = {}, e.get_inventory(defines.inventory.rocket_silo_attached_cargo_unit)
        for _, x in pairs(unit and unit.get_contents() or {}) do cargo[#cargo + 1] = x.name .. "×" .. x.count end
        o[#o + 1] = string.format("下の発射台 (%g, %g): %s、部品 %d、積み荷 %s%s、自動の取り寄せ %s%s", e.position.x, e.position.y, silo_states[e.rocket_silo_status], e.rocket_parts,
          #cargo > 0 and table.concat(cargo, "・") or "なし", unit and string.format("（荷室の空き %d / %d 枠）", unit.count_empty_stacks(), #unit) or "", e.use_transitional_requests and "入" or "切",
          e.use_transitional_requests and free == 0 and "【船の荷物が満杯なので積まれない。要らないかけらを drop で落とす】" or "")
      end
      local stuck = {}
      for _, e in pairs(s.find_entities_filtered{type = "inserter", force = f}) do
        local to, held = e.drop_target, e.held_stack
        local rc, fits = to and to.type == "assembling-machine" and to.get_recipe(), false
        for _, x in pairs(rc and rc.ingredients or {}) do if held.valid_for_read and x.name == held.name then fits = true end end
        if held.valid_for_read and rc and not fits then
          stuck[#stuck + 1] = string.format("(%g, %g) が %s", e.position.x, e.position.y, held.name)
        end
      end
      if #stuck > 0 then o[#o + 1] = "持った品を機械に渡せない腕: " .. table.concat(stuck, "、") .. "。レシピに合わない品なので、腕を外して置き直す" end
      o[#o + 1] = "荷物: " .. (#c > 0 and table.concat(c, "、") or "空")
      local by, ghosts, tiles = {}, {}, 0
      for _, e in pairs(s.find_entities_filtered{force = f}) do
        if e.type == "entity-ghost" then
          local it = e.ghost_prototype.items_to_place_this[1]
          ghosts[it.name] = (ghosts[it.name] or 0) + it.count
        elseif e.type == "tile-ghost" then
          tiles = tiles + 1
        elseif e ~= hub and e.type ~= "cargo-pod" then
          local k = e.name .. (e.status and (" " .. (names[e.status] or e.status)) or "")
          by[k] = (by[k] or 0) + 1
        end
      end
      if tiles > 0 then ghosts["space-platform-foundation"] = tiles end
      local b = {}
      for k, v in pairs(by) do b[#b + 1] = k .. " " .. v end
      table.sort(b)
      o[#o + 1] = "設備: " .. (#b > 0 and table.concat(b, "、") or "本体だけ")
      local g = {}
      for k, v in pairs(ghosts) do
        local h = have[k] or 0
        g[#g + 1] = k .. " " .. v .. (h < v and "（荷物に " .. h .. "。足りない。ロケットで送る）" or "")
      end
      table.sort(g)
      o[#o + 1] = "まだ建っていない印: " .. (#g > 0 and table.concat(g, "、") or "なし")
    end
    rcon.print(table.concat(o, "\n"))
  end
end
if found == 0 then rcon.print("そのプラットフォームはない: " .. want) end
