local s = game.surfaces[1]
local f = game.forces.player
local c = remote.call("claude", "character")
local me = c and c.surface == s and c.position or f.get_spawn_position(s)
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local boss, bd
for _, e in pairs(s.find_entities_filtered{type = "segmented-unit"}) do
  local p = e.position
  if f.is_chunk_visible(s, {math.floor(p.x / 32), math.floor(p.y / 32)}) then
    local d = dist(p, me)
    rcon.print(string.format("%s: 頭 (%.0f, %.0f)、つむぎから %.0f マス、体力 %.0f / %.0f、1 秒に約 %.0f なおる", e.name, p.x, p.y, d, e.health, e.max_health, (e.prototype.healing_per_tick or 0) * 60))
    if not bd or d < bd then boss, bd = e, d end
  end
end
if not boss then rcon.print("見えている所に持ち主はいない（レーダーか、つむぎの目の届く所だけ分かる）") end
local n, empty, armed, mags, least, ammo = 0, 0, 0, 0, nil, nil
local cx, cy = 0, 0
local gun
for _, t in pairs(s.find_entities_filtered{name = "gun-turret", position = me, radius = 60, force = f}) do
  local inv = t.get_inventory(defines.inventory.turret_ammo)
  local m = inv.get_item_count()
  n, mags, gun = n + 1, mags + m, t
  if m == 0 then empty = empty + 1 else
    armed, ammo = armed + 1, ammo or inv.get_contents()[1].name
    cx, cy = cx + t.position.x, cy + t.position.y
    if not least or m < least then least = m end
  end
end
rcon.print(string.format("つむぎから 60 マス以内のガンタレット %d 台、弾倉 %d 個（弾のある台で一番少ないのは %d 個、空 %d 台）", n, mags, least or 0, empty))
if not boss or not ammo then return end
cx, cy = cx / armed, cy / armed
if math.abs(cx - me.x) > 18 or math.abs(cy - me.y) > 9 then
  rcon.print(string.format("【つむぎの画面にタレットが入らない】タレットの真ん中は (%.0f, %.0f)。戦いの間の wait は --on <この星> --look %.0f,%.0f を付けて撮る", cx, cy, cx, cy))
end
local item = prototypes.item[ammo]
local hit = 0
local function sum(effects)
  for _, x in pairs(effects or {}) do if x.type == "damage" and x.damage.type == "physical" then hit = hit + x.damage.amount end end
end
for _, a in pairs(item.get_ammo_type("turret").action or {}) do
  for _, d in pairs(a.action_delivery or {}) do sum(d.target_effects) end
end
hit = hit * (1 + f.get_ammo_damage_modifier("bullet")) * (1 + f.get_turret_attack_modifier("gun-turret"))
local r = (boss.prototype.resistances or {}).physical or {decrease = 0, percent = 0}
hit = math.max(hit - r.decrease, 1) * (1 - r.percent)
local shots = 60 / gun.prototype.attack_parameters.cooldown * (1 + f.get_gun_speed_modifier("bullet"))
local heal = (boss.prototype.healing_per_tick or 0) * 60
local burn = shots / item.magazine_size
rcon.print(string.format("%s: 1 台で 1 秒に約 %.0f 減らし、弾倉を %.1f 個使う（弾倉 1 個で約 %.0f）", ammo, hit * shots, burn, hit * item.magazine_size))
for _, k in pairs{1, 0.5} do
  local net = armed * k * hit * shots - heal
  local who = k == 1 and "全部が届く時" or "半分しか届かない時"
  if net <= 0 then
    rcon.print(who .. ": なおる速さに負けて倒せない。台数を増やす")
  else
    local sec = boss.health / net
    rcon.print(string.format("%s: 倒すまで約 %.0f 秒、1 台に弾倉 %.0f 個要る%s", who, sec, math.ceil(sec * burn), (least or 0) < sec * burn and "（いまの弾では足りない）" or ""))
  end
end
