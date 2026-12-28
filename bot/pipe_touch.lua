local s = game.surfaces[1]
local a = helpers.json_to_table(ARGS)
local function key(x, y) return math.floor(x) .. "," .. math.floor(y) end
local gone, cells = {}, {}
for _, p in pairs(a.gone) do gone[key(p[1], p[2])] = true end
for _, p in pairs(a.pipes) do cells[key(p[1], p[2])] = {x = p[1], y = p[2]} end
local function touching(c)
  local o = {}
  for _, e in pairs(s.find_entities_filtered{area = {{c.x - 1.4, c.y - 1.4}, {c.x + 1.4, c.y + 1.4}}, force = "player"}) do
    if not gone[key(e.position.x, e.position.y)] and e.fluids_count and e.fluids_count > 0 then
      for i = 1, e.fluids_count do
        for _, cn in pairs(e.get_fluid_box_pipe_connections(i) or {}) do
          if cn.connection_type == "normal" and key(cn.target_position.x, cn.target_position.y) == key(c.x, c.y) then
            local f = e.get_fluid(i)
            local ok, want = pcall(function() return e.get_fluid_filter(i) end)
            local name = f and f.name or ok and want and (type(want) == "string" and want or want.name)
            if name then o[#o + 1] = {fluid = type(name) == "string" and name or name.name, from = string.format("%s (%g, %g)", e.name, e.position.x, e.position.y)} end
          end
        end
      end
    end
  end
  return o
end
local seen = {}
for k, c in pairs(cells) do
  if not seen[k] then
    local stack, by, n = {c}, {}, 0
    seen[k] = true
    while #stack > 0 do
      local at = table.remove(stack)
      for _, t in pairs(touching(at)) do
        if not by[t.fluid] then by[t.fluid] = t.from n = n + 1 end
      end
      for _, d in pairs{{0, 1}, {1, 0}, {0, -1}, {-1, 0}} do
        local nk = key(at.x + d[1], at.y + d[2])
        if cells[nk] and not seen[nk] then seen[nk] = true stack[#stack + 1] = cells[nk] end
      end
    end
    if n > 1 then
      local l = {}
      for fluid, from in pairs(by) do l[#l + 1] = fluid .. "（" .. from .. "）" end
      table.sort(l)
      rcon.print(string.format("注意。(%g, %g) から続く管が、違う液体につながる: %s", c.x, c.y, table.concat(l, "、")))
    end
  end
end
