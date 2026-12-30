local q = helpers.json_to_table(ARGS)
local s = game.surfaces[1]
local HEAD = {[0] = "南", [2] = "南西", [4] = "西", [6] = "北西", [8] = "北", [10] = "北東", [12] = "東", [14] = "南東"}
local got, seen, skew = {}, {}, 0
for _, rail in pairs(s.find_entities_filtered{type = {"straight-rail", "half-diagonal-rail", "curved-rail-a", "curved-rail-b"}, position = {q.x, q.y}, radius = q.r}) do
  for _, d in pairs{defines.rail_direction.front, defines.rail_direction.back} do
    local e = rail.get_rail_end(d)
    for _, at in pairs{e.in_signal_location or false, e.out_signal_location or false} do
      if at then
        local k = at.position.x .. "," .. at.position.y .. "," .. at.direction
        if not seen[k] then
          seen[k] = true
          local there = s.find_entities_filtered{type = {"rail-signal", "rail-chain-signal"}, position = at.position, radius = 0.3, limit = 1}[1]
          local free = there or s.can_place_entity{name = "rail-signal", position = at.position, direction = at.direction, force = "player", build_check_type = defines.build_check_type.manual}
          if not HEAD[at.direction] then skew = skew + 1
          elseif free then
            got[#got + 1] = {x = at.position.x, y = at.position.y, dir = at.direction, head = HEAD[at.direction], there = there and there.name,
              d = (at.position.x - q.x) ^ 2 + (at.position.y - q.y) ^ 2}
          end
        end
      end
    end
  end
end
table.sort(got, function(a, b) return a.d < b.d end)
rcon.print(helpers.table_to_json{got = got, skew = skew})
