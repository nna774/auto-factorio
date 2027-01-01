for _, pf in pairs(game.forces.player.platforms) do
  if pf.space_connection and pf.speed < 0.05 then
    rcon.print(string.format("【%s が航路 %s の %.0f%% で進んでいない】燃料・酸化剤・弾を `act.py platform` で見る", pf.name, pf.space_connection.name, pf.distance * 100))
  end
end
