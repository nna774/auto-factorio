local want, count, all = WANT, COUNT, INSIDE
local s = game.surfaces[1]
local f = game.forces.player
local c = remote.call("claude", "character")
if not c or c.surface ~= s then rcon.print("つむぎのいない星の岩は割れない") return end
local function chunk(p) return {math.floor(p.x / 32), math.floor(p.y / 32)} end
local rocks = {}
for _, e in pairs(s.find_entities_filtered{type = "simple-entity", position = c.position, radius = 300}) do
  local m = e.prototype.mineable_properties
  if e.minable and m.products and f.is_chunk_charted(s, chunk(e.position)) then
    for _, p in pairs(m.products) do
      if p.name == want then
        rocks[#rocks + 1] = {e = e, n = (p.amount or (p.amount_min + p.amount_max) / 2) * (p.probability or 1), inside = s.get_territory_for_chunk(chunk(e.position)) ~= nil}
      end
    end
  end
end
local at, o, sum, skipped = c.position, {}, 0, 0
for _, r in pairs(rocks) do if r.inside and not all then skipped = skipped + 1 end end
while #o < count do
  local best, bd
  for i, r in pairs(rocks) do
    if all or not r.inside then
      local d = (r.e.position.x - at.x) ^ 2 + (r.e.position.y - at.y) ^ 2
      if not bd or d < bd then best, bd = i, d end
    end
  end
  if not best then break end
  local r = rocks[best]
  rocks[best] = nil
  at, sum = r.e.position, sum + r.n
  o[#o + 1] = {type = "mine", position = {at.x, at.y}}
end
if #o == 0 then rcon.print("300 マス以内の地図に出ている所に、" .. want .. " の出る岩はない") return end
rcon.print(string.format("岩 %d 個で %s が約 %.0f 個。縄張りの中の岩 %d 個は入れていない（入れるなら --inside）。次の行を do に渡す", #o, want, sum, skipped))
rcon.print(helpers.table_to_json(o))
