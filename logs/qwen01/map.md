# 工場の地図（tick 129316）

- キャラクター: (14, 34.5)
- 手持ち: iron-plate×400、copper-plate×255、coal×133、automation-science-pack×44、iron-gear-wheel×25、wood×8、stone×7、small-electric-pole×1
- 研究済み: automation、automation-science-pack、electric-mining-drill、electronics、logistics、steam-power
- 電柱: 5 本
- 発電 (10.5, 36.5) のあたりの電力網: 使用 0.1MW / 出せる量 0.9MW（9%）、発電機 1 台
- 石炭（直近 10 分の 1 分あたり）: 作る 13 / 使う 10
- 箱の在庫（近ければ手で作るよりここから `take` する）: coal 計 27（27 個 (-27.5, -38.5)） / iron-gear-wheel 計 18（10 個 (2.5, 42.5)、8 個 (21.5, 33.5)） / copper-plate 計 13（13 個 (21.5, 33.5)） / firearm-magazine 計 8（8 個 (-5, -6)）

## 止まっている・詰まっている設備

- 掘り尽くした掘削機 2 台（もう何も掘れない。近くを通る時に `mine` で外し、新しい鉱山で使う）: (21, -26)、(22, -23)
- burner-mining-drill: no_fuel 4 台 (0, -78)、(-29, -38)、(5, -78)、(21, -29)、…
- stone-furnace (23, -29): no_ingredients
- stone-furnace (23, -26): no_ingredients
- stone-furnace (24, -23): no_ingredients
- 燃料が残り 3 個未満: boiler 1 台（(7, 36.5)）
- 壁の外にある設備 26 個（基地のまわりだけ数える。タレット・電柱・ベルト・パイプ・線路は除く。壁で囲うか、中へ移す）: (0, 40) のあたり 8 個（inserter・wooden-chest・boiler）、(40, -40) のあたり 6 個（burner-mining-drill・stone-furnace）、(40, 40) のあたり 5 個（wooden-chest・inserter・assembling-machine-1）、(0, -80) のあたり 4 個（burner-mining-drill・stone-furnace）、(-40, -40) のあたり 2 個（wooden-chest・burner-mining-drill）、(0, 0) のあたり 1 個（crash-site-spaceship）

## 敵（キャラクターから 200 マス以内の表示済みの範囲と、今レーダーに映っている範囲）

- 群れ (112, 169): 7 匹（small-biter×7）
- 巣 (96, 160) あたり: small-worm-turret×1
- 巣 (96, 192) あたり: small-worm-turret×1
- 巣 (128, 160) あたり: small-worm-turret×1、biter-spawner×1

## 採掘機

- burner-mining-drill (21, -26) (1, 0)向き: None → stone-furnace、燃料 coal×7、no_minable_resources
- burner-mining-drill (22, -23) (1, 0)向き: None → stone-furnace、燃料 coal×13、no_minable_resources
- burner-mining-drill (-29, -38) (1, 0)向き: coal → wooden-chest、燃料 空、no_fuel
- burner-mining-drill (0, -78) (1, 0)向き: copper-ore → stone-furnace、燃料 空、no_fuel
- burner-mining-drill (5, -78) (1, 0)向き: copper-ore → stone-furnace、燃料 空、no_fuel
- burner-mining-drill (21, -29) (1, 0)向き: iron-ore → stone-furnace、燃料 空、no_fuel

## かまど

- stone-furnace (2, -78): 投入 copper-ore×59、出力 copper-plate×17、燃料 coal×4、working
- stone-furnace (7, -78): 投入 copper-ore×59、出力 copper-plate×17、燃料 coal×4、working
- stone-furnace (23, -29): 投入 空、出力 空、燃料 coal×7、no_ingredients
- stone-furnace (23, -26): 投入 空、出力 空、燃料 coal×4、no_ingredients
- stone-furnace (24, -23): 投入 空、出力 空、燃料 coal×7、no_ingredients

## 組立機

- assembling-machine-1 (2.5, 39.5): レシピ iron-gear-wheel、出力 空、item_ingredient_shortage
- assembling-machine-1 (21.5, 36.5): レシピ automation-science-pack、出力 空、working

## 研究所

- lab (15.5, 37.5): 中身 automation-science-pack×1、no_research_in_progress

## 箱

- wooden-chest (-27.5, -38.5): 中身 coal×27、normal
- crash-site-spaceship (-5, -6): 中身 firearm-magazine×8、broken
- wooden-chest (2.5, 36.5): 中身 空、normal
- wooden-chest (2.5, 42.5): 中身 iron-gear-wheel×10、normal
- wooden-chest (21.5, 33.5): 中身 copper-plate×13、iron-gear-wheel×8、normal
- wooden-chest (21.5, 39.5): 中身 空、normal

## 発電

- 電力網 (10.5, 36.5) のあたり: 今の発電 0.1MW / 出せる量 0.9MW（9%）、発電機 1 台
- offshore-pump (6.5, 39.5): working
- boiler (7, 36.5): working、燃料 空
- steam-engine (10.5, 36.5): working

## インサーター（つかむ所 → 置く所）

- inserter: assembling-machine-1 → wooden-chest が 2 個
- inserter: wooden-chest → assembling-machine-1 が 2 個
  - (2.5, 37.5) wooden-chest → assembling-machine-1
  - (2.5, 41.5) assembling-machine-1 → wooden-chest
  - (21.5, 34.5) wooden-chest → assembling-machine-1、waiting_for_space_in_destination
  - (21.5, 38.5) assembling-machine-1 → wooden-chest

## ベルト

- なし

## その他

- pipe

## 見つけている資源（マップに表示済みの範囲）

- coal: 中心 (-152, -116)、範囲 x -160〜-144・y -126〜-108、248 マス（うち何も建っていないのは 248 マス）、残り 787,481
- coal: 中心 (-39, -38)、範囲 x -48〜-28・y -48〜-28、268 マス（うち何も建っていないのは 265 マス）、残り 180,548
- copper-ore: 中心 (-2, -89)、範囲 x -16〜10・y -100〜-78、474 マス（うち何も建っていないのは 462 マス）、残り 418,283
- iron-ore: 中心 (33, -35)、範囲 x 14〜48・y -50〜-20、746 マス（うち何も建っていないのは 732 マス）、残り 437,541
- stone: 中心 (-48, -64)、範囲 x -56〜-40・y -74〜-54、266 マス（うち何も建っていないのは 266 マス）、残り 215,938

キャラクターから 200 マスより遠い物:

- stone: (-214, 81) 残り 443,177

鉱床の中の空き具合は `python3 bot/act.py grid X1,Y1 X2,Y2` で文字の絵にして見られる。
