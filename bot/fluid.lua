local s = game.surfaces[1]
local function at(p) return string.format("(%g, %g)", math.floor(p.x * 2 + 0.5) / 2, math.floor(p.y * 2 + 0.5) / 2) end
local function fname(v) if not v then return nil end if type(v) == "string" then return v end return v.name end
local PIPES = { pipe = true, ["pipe-to-ground"] = true }
local KIND = { input = "入れる口", output = "出す口", ["input-output"] = "出入りの口", none = "口" }

local function box_info(e, i)
  local pr = e.get_fluid_box_prototype(i)
  if type(pr) == "table" and pr[1] then pr = pr[1] end
  local kind = pr and pr.production_type or "none"
  local ok, flt = pcall(function() return e.get_fluid_filter(i) end)
  local want = ok and fname(flt) or nil
  if not want and pr and pr.filter then want = fname(pr.filter) end
  local f = e.get_fluid(i)
  local now = f and string.format("%s %.0f", f.name, f.amount) or "空"
  return kind, want, now
end

local function walk_net(start, idx, limit)
  local seen, ends, pipes, open = {}, {}, 0, {}
  local stack = { { start, idx } }
  while #stack > 0 and pipes < limit do
    local top = table.remove(stack)
    local e, i = top[1], top[2]
    local key = e.unit_number .. ":" .. i
    if not seen[key] then
      seen[key] = true
      if PIPES[e.type] then
        pipes = pipes + 1
        local linked, loose = 0, nil
        for _, cn in pairs(e.get_fluid_box_pipe_connections(i) or {}) do
          if cn.target then
            linked = linked + 1
            stack[#stack + 1] = { cn.target, cn.target_fluidbox_index }
          elseif cn.connection_type == "normal" then
            loose = loose or cn.target_position
          end
        end
        if loose and (e.type == "pipe-to-ground" or linked <= 1) then open[#open + 1] = at(loose) end
      elseif e == ROOT then
      else
        local kind, want = box_info(e, i)
        local rc = (e.type == "assembling-machine" or e.type == "furnace") and e.get_recipe() or nil
        ends[#ends + 1] = string.format("%s %s の%s%s%s", e.name, at(e.position), KIND[kind] or kind,
          want and ("（" .. want .. "）") or "", rc and ("、レシピ " .. rc.name) or "")
      end
    end
  end
  return ends, pipes, open
end

local function net_text(target, tidx)
  local ends, pipes, open = walk_net(target, tidx, ARG.limit)
  local t = {}
  if pipes > 0 then t[#t + 1] = "管 " .. pipes .. " 本" .. (pipes >= ARG.limit and "以上" or "") end
  if #ends > 0 then t[#t + 1] = table.concat(ends, "、") else t[#t + 1] = "行き止まり（建物につながっていない）" end
  if #open > 0 then t[#t + 1] = "管の行き止まり " .. table.concat(open, " ", 1, math.min(#open, 6)) .. (#open > 6 and " ..." or "") end
  return table.concat(t, " → ")
end

ROOT = nil
local es = s.find_entities_filtered { position = { ARG.x, ARG.y }, radius = 0.8, force = "player" }
local e
for _, x in pairs(es) do if x.fluids_count and x.fluids_count > 0 then e = x break end end
if not e then rcon.print("液体の建物がない " .. at({ x = ARG.x, y = ARG.y })) return end
ROOT = e
local o = {}
local rc = (e.type == "assembling-machine" or e.type == "furnace") and e.get_recipe() or nil
o[#o + 1] = e.name .. " " .. at(e.position) .. (e.supports_direction and (" d" .. e.direction) or "") .. (rc and ("、レシピ " .. rc.name) or "")
if PIPES[e.type] then
  local fl = e.get_fluid(1)
  o[#o + 1] = "  中身 " .. (fl and string.format("%s %.0f", fl.name, fl.amount) or "空") .. "。この管の流れ: " .. net_text(e, 1)
else
  for i = 1, e.fluids_count do
    local kind, want, now = box_info(e, i)
    local cns = e.get_fluid_box_pipe_connections(i) or {}
    if #cns > 0 then
      o[#o + 1] = string.format("  %d. %s%s 中身 %s", i, KIND[kind] or kind, want and ("（" .. want .. "）") or "", now)
      for _, cn in pairs(cns) do
        local head = "     口 " .. at(cn.position) .. (cn.connection_type == "underground" and "（地下）" or "") .. ": "
        if cn.target then
          o[#o + 1] = head .. net_text(cn.target, cn.target_fluidbox_index)
        else
          local there = s.find_entities_filtered { position = cn.target_position, radius = 0.3, force = "player" }[1]
          o[#o + 1] = head .. "つながっていない。" .. at(cn.target_position) .. " に" ..
            (there and (" " .. there.name .. (there.fluids_count and there.fluids_count > 0 and " があるが、向きか口が合っていない" or " がある（液体の建物でない）。ふさがっている")) or "管を置けばつながる")
        end
      end
    end
  end
end
rcon.print(table.concat(o, "\n"))
