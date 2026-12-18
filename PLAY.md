# PLAY.md（1 話を撮るセッションに渡すファイル）

このファイルを読んで 1 話ぶんプレイし、動画・サムネイル・概要欄まで作る。
「方針」はユーザーが書き換える欄で、手順より優先する。目標を決めるたびに読み直すこと。

# 方針（ユーザーが書き換える）


## 大きな方針

- 序盤は手作業を減らす自動化を優先する（燃料・材料の運搬をベルトに）。
- 見ていて分かりやすい手を選ぶ。凝った最適化より、何をしているか伝わる配置。

## 次にやってほしいこと

- （第 2 話）分配器を使って、ボイラーと銅ラインにも石炭を自動で届ける。その先は任せる。

## 避けてほしいこと

- 

## メモ（気づいたこと・リクエスト）

- 

# 手順（Claude が保守する）

1 話ぶんのプレイを撮り、動画・サムネイル・概要欄まで作るための手順。
背景や決定の経緯は `NOTES.md` を見る。

## 始める前に

1. このファイル冒頭の「方針」を読む。**目標を決めるたび（場面の切れ目ごと）に読み直す**。ユーザーはプレイ中に口を挟まず、そこを書き換えて介入する。
2. 前の話の `video/out/epNN/description.md` の「今回やったこと」と「次回は〜」を読み、続きから始める。
3. サーバーとカメラが動いているか確かめる。
   - `python3 bot/act.py status` が返れば動いている。
   - 止まっていれば `./server/start.sh`（続きから。`--new` は新マップなので使わない）を裏で起動し、次に `./camera/start.sh` を裏で起動し、`python3 bot/act.py camera` で観戦視点にする。
4. `logs/current-episode` に話数（例 `ep02`）を書く。タイムラインは `logs/epNN/`、スクショは `frames/epNN/` に分かれる。

## 冒頭

- 最初の `say` は「今回もFactorioをプレイしていくよ。<今回の目標の説明>」。
- `python3 bot/act.py goal '<目標>'` で画面の目標を設定する。

## プレイ

- 操作は `python3 bot/act.py do '<JSON タスク列>'`。種類は walk / mine / craft / place / insert / take / wait。
  - craft は `"wait": false` で歩きながら作らせる。棒立ちを避ける。
  - キューが空になると自動で時間が止まる。考えている間は止まっている。
- 実況は `python3 bot/act.py say '<セリフ>'`。**操作の前に**「何を・なぜやるか」を言う。1 場面 1〜3 文、つむぎの口調（「〜するよ」「〜だね」、二人称はオタクくん）。
- 失敗やうっかりは隠さず実況のネタにする。
- 自由に Lua を使う時は `python3 bot/act.py lua '<code>'`。`--` コメントは書けない（改行がスペースになる）。
- 置く前に `can_place_entity`（`build_check_type=manual`）で確かめると失敗が減る。採掘機の置き場所は `act.py spot` で探せる。
- 燃料切れ（採掘機・かまど・ボイラー）に気をつける。

## 1 話の長さと締め

- 目標をいくつかこなし、10〜20 分に届いて区切りのいいところで締める。目安はタイムラインの `say` が 45〜60 個、ゲーム内 15000〜25000 tick 程度（第 1 話は say 45 個・約 56000 tick）。
- 締めは「今回やったことのまとめ」→「感想」→「次回は〜。オタクくん、また見てね！」の順。

## 動画にする

1. 読みチェック: `python3 video/yomi.py check --episode epNN`。誤読は `logs/yomi.json` に足す（`voicevox-yomi` スキル参照）。
2. 書き出し: `python3 video/make_video.py --episode epNN` を**裏で**実行（数十分かかる）。出力は `video/out/epNN/episode.mp4`。
3. サムネイル: 見栄えのする場所で `game.take_screenshot{..., daytime=0, show_gui=false, path="thumb/epNN.png"}` を撮り、
   `python3 video/thumbnail.py camera/write/script-output/thumb/epNN.png video/out/epNN/thumbnail.png '<題>' 'AIがFactorioを実況プレイ #N'`。主役の設備が文字の帯に隠れないか目で確かめる。
4. 概要欄: `video/out/epNN/description.md` にタイトル・今回やったこと・次回予告・クレジット（第 1 話の形式に揃える）。
5. 動画とサムネイルをユーザーに送る。動画は 30MB を超えるとスマホに届かない。

## 守ること

- `server/rcon-password` の中身を表示しない。
- `assets/tsumugi/` は再配布禁止。公開リポジトリに入れない。
- サーバーを `--new` で起動し直さない（世界が消える）。
