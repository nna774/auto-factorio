local p = game.players[1]
if not (p and p.connected) then if ALWAYS then rcon.print("カメラがつながっていないので、画面の警告は読めない") end return end
local AGAIN = 36000
local told = storage.told_alerts or {}
storage.told_alerts = told
local names, o = {}, {}
for k, v in pairs(defines.alert_type) do names[v] = k end
local JA = {no_material_for_construction = "建てる物・入れる物が倉庫にない", not_enough_construction_robots = "建設ロボットが足りない", not_enough_repair_packs = "リペアキットが足りない", no_storage = "ロボットの荷物の置き場がない", no_roboport_storage = "ロボットの置き場がない", turret_out_of_ammo = "タレットの弾切れ", no_platform_storage = "船の荷物の置き場がない", fluid_mixing = "液体が混ざっている", expansion_base_built = "新しい巣ができた", entity_under_attack = "攻撃されている", entity_destroyed = "壊された", train_out_of_fuel = "列車の燃料切れ", train_no_path = "列車の行く道がない", pipeline_overextended = "パイプが長すぎる", unclaimed_cargo = "受け取り手のない荷物", collector_path_blocked = "回収機の口がふさがっている", platform_tile_building_blocked = "足場が置けない"}
for index, types in pairs(p.get_alerts{}) do
  local s = game.surfaces[index]
  for kind, list in pairs(types) do
    local kname = names[kind]
    local fight = kname == "turret_fire" or kname == "entity_under_attack" or kname == "entity_destroyed"
    if #list > 0 and kname ~= "turret_fire" and (ALWAYS or not fight) then
      local what, first = {}, nil
      for _, a in pairs(list) do
        local e = a.target
        local n = e and e.valid and (e.name == "entity-ghost" and "印 " .. e.ghost_name or e.name == "item-request-proxy" and e.proxy_target and e.proxy_target.name or e.name) or a.prototype and a.prototype.name or "?"
        what[n] = (what[n] or 0) + 1
        first = first or a.position or e and e.valid and e.position
      end
      local l = {}
      local where = s.platform and s.platform.name or s.name
      local fresh = ALWAYS
      for n, c in pairs(what) do
        l[#l + 1] = n .. " " .. c
        local key = where .. kname .. n
        if game.tick - (told[key] or -AGAIN) >= AGAIN then fresh = true told[key] = game.tick end
      end
      table.sort(l)
      if fresh then o[#o + 1] = string.format("%s%s: %s%s", where == "nauvis" and "" or where .. " の ", JA[kname] or kname, table.concat(l, "・"), first and string.format("（例 (%g, %g)）", first.x, first.y) or "") end
    end
  end
end
table.sort(o)
rcon.print(table.concat(o, "\n"))
