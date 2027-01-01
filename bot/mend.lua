local f = game.forces.player
local c = remote.call("claude", "character")
local s, me = c.surface, c.position
local function say(t) rcon.print(helpers.table_to_json(t)) end
local hurt, total = {}, 0
local inv = c.get_main_inventory()
for i = 1, #inv do
  local st = inv[i]
  local proto = st.valid_for_read and st.health < 1 and st.prototype.place_result
  if proto and proto.get_max_health() > 0 then
    hurt[#hurt + 1] = {item = st.name, entity = proto, n = st.count}
    total = total + st.count
  end
end
if total == 0 then say{none = true} return end
local robots
for _, net in pairs(s.find_logistic_networks_by_construction_area(me, f)) do
  if net.all_construction_robots > 0 and net.get_item_count("repair-pack") > 0 then robots = net end
end
local used, spots, counts = {}, {}, {}
local function free(p, w, h)
  for _, u in pairs(used) do
    if math.abs(u.x - p.x) < (u.w + w) / 2 + 1 and math.abs(u.y - p.y) < (u.h + h) / 2 + 1 then return false end
  end
  if math.abs(me.x - p.x) < w / 2 + 1 and math.abs(me.y - p.y) < h / 2 + 1 then return false end
  return true
end
local ring = {}
for dx = -20, 20 do for dy = -20, 20 do ring[#ring + 1] = {dx, dy, dx * dx + dy * dy} end end
table.sort(ring, function(a, b) return a[3] < b[3] end)
for _, h in ipairs(hurt) do
  local w, t = h.entity.tile_width, h.entity.tile_height
  local left = h.n
  for _, d in ipairs(ring) do
    if left == 0 or #spots >= LIMIT then break end
    local p = {x = math.floor(me.x) + d[1] + (w % 2) / 2, y = math.floor(me.y) + d[2] + (t % 2) / 2}
    local covered = not robots
    if robots and free(p, w, t) then
      for _, net in pairs(s.find_logistic_networks_by_construction_area(p, f)) do covered = covered or net.network_id == robots.network_id end
    end
    if covered and free(p, w, t) and s.can_place_entity{name = h.entity.name, position = p, force = f, build_check_type = defines.build_check_type.manual} then
      used[#used + 1] = {x = p.x, y = p.y, w = w, h = t}
      spots[#spots + 1] = {item = h.item, entity = h.entity.name, position = {p.x, p.y}}
      left = left - 1
    end
  end
end
say{spots = spots, total = total, robots = robots and robots.available_construction_robots, kits = robots and robots.get_item_count("repair-pack") or c.get_item_count("repair-pack")}
