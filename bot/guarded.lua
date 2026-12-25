local function guarded(s, p)
  local near = {force = "player", position = p, radius = 60, limit = 1}
  near.type = {"mining-drill", "furnace", "assembling-machine", "lab", "container", "logistic-container", "transport-belt", "straight-rail", "train-stop", "roboport", "boiler", "generator", "reactor", "offshore-pump", "storage-tank", "rocket-silo", "solar-panel", "accumulator", "beacon"}
  if s.count_entities_filtered(near) > 0 then return "設備" end
  near.type = "radar"
  return s.count_entities_filtered(near) > 0 and "レーダー" or nil
end
