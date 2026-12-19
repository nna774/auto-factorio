# PLAY.md（1 話を撮るセッションに渡すファイル）

このファイルの手順で 1 話ぶんプレイし、動画・サムネイル・概要欄まで作る。
ユーザーの方針は `DIRECTION.md` にあり、この手順より優先する。目標を決めるたびに読み直すこと。
この手順は道具担当の Claude が保守する。プレイ中に気づいた改善点は、ここを直さずに最後の報告で伝える。
背景や決定の経緯は `NOTES.md` を見る。

## 始める前に

1. `DIRECTION.md` を読む。**目標を決めるたび（場面の切れ目ごと）に読み直す**。ユーザーはプレイ中に口を挟まず、そこを書き換えて介入する。
2. `LESSONS.md`（過去にハマったこと）を全部読む。
3. `EPISODES.md` の一番下（前回の話）を読む。前の話の `video/out/epNN/description.md` の「次回は〜」と、終わりの地図 `logs/<前の話>/map.md` も読む。それより前の話の記録の場所も `EPISODES.md` にある。始めたら `python3 bot/act.py map` を打ち、前回の地図から変わっていないか確かめる。
4. サーバーとカメラが動いているか確かめる。
   - `python3 bot/act.py status` が返れば動いている。
   - 止まっていれば `./server/start.sh ep<前の話>-end`（前の話の終わりのセーブを名前で指定する。名前なしだとゲームが選ぶセーブが前の話のものとは限らない。`--new` は新マップなので使わない）を裏で起動し、次に `./camera/start.sh` を裏で起動し、`python3 bot/act.py camera` で観戦視点にする。
5. `logs/current-episode` に話数（例 `ep02`）を書く。タイムラインは `logs/epNN/`、スクショは `frames/epNN/` に分かれる。

## 冒頭

- 最初の `say` は「今回もFactorioをプレイしていくよ。<今回の目標の説明>」。
- `python3 bot/act.py goal '<目標>'` で画面の目標を設定する。

## プレイ

- 操作は `python3 bot/act.py do '<JSON タスク列>'`。種類は walk / mine / craft / place / insert / take / recipe / repair / wait。
  - 地下ベルトは `place` に `"underground": "input"` / `"output"` を付けて入口・出口を決める。
  - 組立機のレシピは `{"type":"recipe","position":[x,y],"recipe":"..."}`（手の届く所だけ）。Lua の `set_recipe` で離れた所から決めない。
  - 木や資源を掘るには 2.7 マス以内まで近づく（建物の 10 マスとは違う）。`walk` の `radius` は、資源なら 0.5 程度、木・岩なら 2 にする（木や岩には当たり判定があり、0.5 だと近づけず `stuck` になる）。
  - 鉱床の上の設備に `insert` / `take` する時は、`"name": "burner-mining-drill"` のように設備名を必ず付ける（省くと足元の資源を掴む）。
  - 研究は `python3 bot/act.py research <名前> [<名前> ...]` で予約の列に積む。研究所は一度に 1 つしか研究しないが、列に 2〜3 個積んでおけば終わり次第次へ進む。`status` の `research:` 行が `NONE (labs idle)` なら研究所が止まっているので、すぐ積む。名前なしの `research` は列を見るだけ。
  - インサーターと採掘機は、受け取る側（ベルト・かまど・組立機・箱）を先に置き、最後に置く。先に置くと物を地面にこぼす。こぼした物は `mine` に `"name":"item-on-ground"` で拾う。
  - craft は `"wait": false` で歩きながら作らせる。棒立ちを避ける。
  - キューが空になると自動で時間が止まる。考えている間は止まっている。
  - 鉱石と石炭など 2 種類を混ぜて運ぶ行き止まりのベルトは、片方の車線が使われ残った物で埋まり、その車線に落とす採掘機が止まる。終わりにインサーターと箱の「逃がし」を置く（箱が満杯になったら中身を取り出す）。`act.py map` の困りごとに `waiting_for_space_in_destination` の採掘機があれば、落とし先の車線の中身が添えてある。新しい設備は置いた後に `map` か `status` で本当に動いているか確かめる。
  - `wait` の前や作業場所を決める時は、ベルトの上に立たない（キャラもベルトで運ばれ、次の `place` が届かなくなる）。
  - `wait` は置く前の数十 tick など短い間合いにだけ使う。クラフトや研究の完了を長く待つ時は、その間に燃料の補給・板の回収・採掘など別の仕事を積む。棒立ちは動画にそのまま映る（第 2 話で 1500・2400 tick の待ちがあった）。
- 実況は `python3 bot/act.py say '<セリフ>'`。**操作の前に**「何を・なぜやるか」を言う。1 場面 1〜3 文、つむぎの口調（「〜するよ」「〜だね」）。「オタクくん」は見ている人（二人称）で、プレイしている自分を指すのに使わない。自分のことは主語を省くか、一人称「あーし」。
- 失敗やうっかりは隠さず実況のネタにする。
- ハマったら（固まった、やり直した、思った通りに動かなかった）、その場で `LESSONS.md` に 1 件書き足す。起きたこと・なぜ・次はこうする、の 3 行。`LESSONS.md` はプレイ担当も書き換えてよい。
  - `mine` は対象の `name` を付ける（木なら `"name": "tree-..."` 等）。資源は `count` を付けないと 1 個で止まる。
  - `take` は中身を全部取り出す。中身を見るだけなら `python3 bot/act.py peek <x> <y>`。
  - ベルトの上の物は、`take` に `"name": "transport-belt"`（地下ベルト・分配器も同様）と、要るなら `"item"`・`"count"` を付けて拾う。ベルトを掘って敷き直さない。
  - 傷んだ設備は `{"type":"repair","position":...,"name":...}` で、手持ちの修理パックを使って直す（満タンまで、またはパックが尽きるまで）。
  - 近くで置く物を作る時は、`craft` を既定（`wait` あり）で積む。`"wait": false` で積んですぐ `place` すると、できる前に着いて `no ... in inventory` で止まる。
- 自由に Lua を使う時は `python3 bot/act.py lua '<code>'`。`--` コメントは書けない（改行がスペースになる）。
- 置く前に `can_place_entity`（`build_check_type=manual`）で確かめると失敗が減る。採掘機の置き場所は `act.py spot` で探せる。
- 燃料切れ（採掘機・かまど・ボイラー）に気をつける。
- 組立機が材料不足（`item_ingredient_shortage`）の時は、材料が足りないのか運ぶ手が足りないのかを先に見る。手前のベルトが満杯なら、投入インサーターを足す（組立機 1 の歯車は 1 秒に鉄板 2 枚を使い、インサーター 1 本では運びきれない）。
- 死んだら（`do` の結果に `died at ... by ...`）、巻き戻さず実況のネタにする。キャラは原点に作り直され、持ち物は死んだ所の死体に残る。`take` に `"name": "character-corpse"` を付けて取り戻す（死体は時間で消えるので早めに）。どうにもならない時だけ、目標の頭のセーブ `epNN-goal`（`goal` を打つたびに上書きされる）に戻すかを司令塔に相談する。
- `do` が落ちたり返らなくなったら、まず `python3 bot/act.py lua 'game.tick_paused=true'` で止める。
- 分配器（splitter）で石炭を分ける時、手前の分岐先から満たされ、奥のラインが飢えやすい。長いベルトの先が足りない時は `splitter_output_priority`（`"left"`/`"right"`）で奥側を優先する（第 2 話で鉄ラインがこうなった）。
- 石炭が片側の車線に乗るベルトを新しく長く敷くと、その車線が埋まるまで石炭を吸う（140 マスで約 500 個）。敷く前に燃料の少ない設備を確かめておく。
- インサーターの `direction` は**掴む側**を指す（2.x）。置いたら `pickup_position` / `drop_position` で向きを確かめる。第 1 話では組立機側もかまど側も逆に置いた。
- スクショはアルトモード（`show_entity_info`）で撮っている。組立機のレシピ・箱やかまどの中身・ベルトの向きが写るので、実況で触れてよい。

## 1 話の長さと締め

- 目標をいくつかこなし、10〜20 分に届いて区切りのいいところで締める。尺は `python3 video/estimate.py` で見積もる（話数を省くと `logs/current-episode` の話）。VOICEVOX を呼ばず、セリフの文字列（読み置き換え後）のかな・漢字・句読点の数から音声の長さを出し、操作部は書き出しと同じ計算をする。すぐ終わり、実際の書き出しとの差は 1 話で ±6 秒ほど。目標をこなすたびに打って、締める前にも確かめる。
  - 尺のほとんどはセリフで決まる（第 3 話はセリフ 10 分・操作 52 秒）。say の数ではなく文字数が効く。目安はかな 1 字 0.09 秒、漢字 1 字 0.16 秒、読点 1 個 0.5 秒、セリフ 1 本ごとに 0.85 秒。
  - `--voicevox` を付けると VOICEVOX の `audio_query` で測る（差は ±2 秒ほど。比べたい時の参考用）。
- 書き出した動画が 8 分 30 秒を切ったら、目標をもう 1 つこなしてから締める。締めのセリフ（まとめ・感想・次回予告）を録り直す必要があるので、古い締めは `video/lines.py` で消すか、後半へのつなぎに書き換える。
  - 足す目標は、新しい設備でなくてもよい。今ある工場の最適化（詰まっている所や足りない所を見つけて直す、並びを整える）も立派な 1 目標である。`act.py map` の困りごとの一覧が手がかりになる。
- 締めは「今回やったことのまとめ」→「感想」→「次回は〜。オタクくん、また見てね！」の順。

## 動画にする

- セリフを直す時は `python3 video/lines.py epNN list [検索語]` で探し、`replace` / `set` / `insert` / `delete` で直す。書き出しは変わった場面だけ作り直すので速い。
1. 読みチェック: `python3 video/yomi.py check --episode epNN`。誤読は `logs/yomi.json` に足す（`voicevox-yomi` スキル参照）。
2. 書き出し: `python3 video/make_video.py --episode epNN` を**裏で**実行（部品は CPU の半分の数ずつ並列に作る。`--jobs N` で変えられる。ゲームを動かしながらなら 2〜4 が目安）。出力は `video/out/epNN/episode.mp4`。8 分 30 秒を切っていたら、サーバーを止めずにプレイに戻る（上の「1 話の長さと締め」）。
3. サムネイル: 見栄えのする場所で `game.take_screenshot{..., daytime=0, show_gui=false, show_entity_info=true, path="thumb/epNN.png"}` を撮り、
   `python3 video/thumbnail.py camera/write/script-output/thumb/epNN.png video/out/epNN/thumbnail.png '<題>' 'AIがFactorioを実況プレイ #N'`。主役の設備が文字の帯に隠れないか目で確かめる。
4. BGM: 曲名・作曲者・ファイルは `video/bgm-tracks.json` にある（調べに行かなくてよい）。`assets/bgm/` の曲から、`NOTES.md` の「BGM の使用履歴」にない曲を選び、`python3 video/bgm.py video/out/epNN/episode.mp4 assets/bgm/<id>.mp3 video/out/epNN/final.mp4` で重ねる。公開用はこの `final.mp4`。使った曲を履歴に足す。
5. 概要欄: `video/out/epNN/description.md` にタイトル・今回やったこと・次回予告・クレジット（BGM の曲名と作曲者も。第 1 話の形式に揃える）。
6. YouTube に非公開で上げる: `tools/youtube-upload epNN`（概要欄・サムネイル・再生リスト「factorio」まで入る。公開はユーザーが確かめてから行う）。上げた後で直したら `tools/youtube-upload epNN --replace` で上げ直す（前の動画は消え、再生リストからも外れる）。
7. `final.mp4` とサムネイルをユーザーに送る。動画は 30MB を超えるとスマホに届かない。

## 話の終わり

- `python3 bot/act.py map logs/epNN/map.md` で工場の地図を書き出し、`python3 bot/act.py save epNN-end` でセーブしてから、サーバーとカメラを止める。次の話はこの地図から始める。
- 最後に報告を `logs/epNN/report.md` に書いてコミットする。中身は、動画・サムネイル・概要欄のパス、動画の長さ、使った BGM、`LESSONS.md` に足した項目、手順や道具の改善点。
- 報告を書いたら、司令塔のセッション「Factorio実況動画の制作」に `SendMessage` で知らせる（宛名はこの名前。`ListAgents` で確かめられる）。届かなくても `report.md` が残るので、送れなかったら諦めてよい。
- 予約タスク（cron）で動いている時は、`PushNotification` でもユーザーに「第 N 話ができた」と知らせる。

## 守ること

- `server/rcon-password` の中身を表示しない。
- `assets/tsumugi/` は再配布禁止。公開リポジトリに入れない。
- サーバーを `--new` で起動し直さない（世界が消える）。
