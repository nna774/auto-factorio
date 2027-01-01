local s = game.surfaces[1]
local letters = {water = "w", ["crude-oil"] = "C", ["heavy-oil"] = "H", ["light-oil"] = "L", ["petroleum-gas"] = "g", lubricant = "b", ["sulfuric-acid"] = "a", steam = "v", lava = "V", ["molten-iron"] = "F", ["molten-copper"] = "U", ["thruster-fuel"] = "f", ["thruster-oxidizer"] = "x"}
local arrow = {[0] = "^", [4] = ">", [8] = "v", [12] = "<"}
local skip = {character = true, ["logistic-robot"] = true, ["construction-robot"] = true, corpse = true, ["character-corpse"] = true, resource = true, ["item-entity"] = true, smoke = true, ["smoke-with-trigger"] = true, fire = true, unit = true, ["entity-ghost"] = true, ["tile-ghost"] = true, ["cargo-pod"] = true}
local g, used = {}, {}
for y = Y1, Y2 do
  g[y] = {}
  for x = X1, X2 do
    local t = s.get_tile(x, y)
    g[y][x] = t.valid and t.collides_with("player") and "~~" or ". "
  end
end
for _, e in pairs(s.find_entities_filtered{area = {{X1, Y1}, {X2 + 1, Y2 + 1}}}) do
  if not skip[e.type] then
    local ch = "##"
    if e.type == "pipe" or e.type == "pipe-to-ground" then
      local f = e.get_fluid(1)
      local l = f and (letters[f.name] or "?") or "p"
      if f then used[l] = f.name end
      ch = l .. (e.type == "pipe" and l or arrow[e.direction] or "?")
    elseif e.type == "tree" or e.type == "simple-entity" then ch = "t "
    elseif e.type == "electric-pole" then ch = "+ "
    elseif e.type:find("belt") or e.type == "splitter" then ch = "=="
    elseif e.type == "inserter" then ch = "i "
    elseif e.type:find("rail") then ch = "rr" end
    local b = e.bounding_box
    for y = math.max(Y1, math.floor(b.left_top.y + 0.01)), math.min(Y2, math.ceil(b.right_bottom.y - 0.01) - 1) do
      for x = math.max(X1, math.floor(b.left_top.x + 0.01)), math.min(X2, math.ceil(b.right_bottom.x - 0.01) - 1) do g[y][x] = ch end
    end
  end
end
local o = {}
for y = Y1, Y2 do
  local r = {}
  for x = X1, X2 do r[#r + 1] = g[y][x] end
  o[#o + 1] = string.format("%6d ", y) .. table.concat(r)
end
local k = {}
for l, n in pairs(used) do k[#k + 1] = l .. "=" .. n end
table.sort(k)
o[#o + 1] = "1 マス 2 字。" .. (#k > 0 and table.concat(k, "、") .. "、" or "") .. "pp=空のパイプ、地下は口の向き（^>v<）、##=設備、===ベルト、i=腕、+=電柱、rr=線路、~~=水や溶岩、t=木や岩、.=空き"
rcon.print(table.concat(o, "\n"))
