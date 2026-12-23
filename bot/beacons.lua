local s = game.surfaces[1]
local arg = helpers.json_to_table(ARGS)
local function pos(p) return {x = p.x or p[1], y = p.y or p[2]} end
local function mods(e)
  local sum, used, inv = 0, 0, e.get_module_inventory()
  if not inv then return 0, 0, 0 end
  for i = 1, #inv do
    local st = inv[i]
    if st.valid_for_read then
      local ef = st.prototype.get_module_effects(st.quality) or {}
      sum, used = sum + (ef.speed or 0), used + 1
    end
  end
  return sum, used, #inv
end
local proto = prototypes.entity["beacon"]
local eff, profile, reach = proto.distribution_effectivity, proto.profile, proto.get_supply_area_distance()
local function through(n, sum) return n > 0 and sum * eff * (profile[math.min(n, #profile)] or 1) or 0 end
local plus = (prototypes.item[arg.module or "speed-module"].get_module_effects() or {}).speed or 0
local out, seen = {}, {}
local function pct(v) return string.format("%.0f%%", (1 + v) * 100) end
local function report(e, new, head)
  local allowed, er = e.prototype.allowed_effects, e.prototype.effect_receiver
  if seen[e.unit_number] or not (allowed and allowed.speed) or not (er and er.uses_beacon_effects) then return end
  seen[e.unit_number] = true
  local own, used, slots = mods(e)
  local sum, list = 0, e.get_beacons() or {}
  for _, b in pairs(list) do sum = sum + (mods(b)) end
  local n = #list
  local rest = (e.speed_bonus or 0) - own - through(n, sum)
  local now = rest + own + through(n, sum)
  local rc = (e.type == "assembling-machine" or e.type == "furnace") and e.get_recipe()
  local l = string.format("  %s%s (%g, %g): ", e.name, rc and (" " .. rc.name) or "", e.position.x, e.position.y)
  if new then
    l = l .. string.format("ビーコン %d→%d 台、速さ %s→%s", n, n + 1, pct(now), pct(rest + own + through(n + 1, sum + 2 * plus)))
  else
    l = l .. string.format("ビーコン %d 台、速さ %s", n, pct(now))
  end
  if slots > used then
    l = l .. string.format("。モジュールの空き枠 %d（%s を挿すと、ビーコンを足さなくても %s）", slots - used, arg.module or "speed-module", pct(now + (slots - used) * plus))
  end
  out[#out + 1] = l
end
for _, p in ipairs(arg.new or {}) do
  p = pos(p)
  local d = reach + 1.5
  out[#out + 1] = string.format("ビーコン (%g, %g) が届く機械（%s 2 個のつもり。台数が増えるほど 1 台の効きは落ちる）:", p.x, p.y, arg.module or "speed-module")
  local k = #out
  for _, e in pairs(s.find_entities_filtered{area = {{p.x - d, p.y - d}, {p.x + d, p.y + d}}, force = "player", type = {"assembling-machine", "furnace", "mining-drill", "lab", "rocket-silo"}}) do report(e, true) end
  if #out == k then out[#out + 1] = "  1 台も届かない" end
end
for _, p in ipairs(arg.now or {}) do
  p = pos(p)
  for _, b in pairs(s.find_entities_filtered{position = p, radius = 0.6, type = "beacon", force = "player"}) do
    local m = select(2, mods(b))
    out[#out + 1] = string.format("ビーコン (%g, %g)（モジュール %d / 2）が届く機械:", b.position.x, b.position.y, m)
    local k = #out
    for _, e in pairs(b.get_beacon_effect_receivers()) do report(e, false) end
    if #out == k then out[#out + 1] = "  新しく届いた機械はない" end
  end
end
rcon.print(table.concat(out, "\n"))
