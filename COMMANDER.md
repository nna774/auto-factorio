# COMMANDER.md（司令塔のセッションがやること）

司令塔は、道具と手順を受け持つセッションである。1 話ごとのプレイと動画づくりは、話ごとのプレイ担当セッションがやる。
司令塔は各話を振り返り、そこで出た学びを道具と手順に移す。そのうえで次の話を始める。

## 受け持つもの

- 道具: `bot/`（`act.py`・`map.lua`・`factory_map.py`）、`server/write/scenarios/claude-freeplay/bot.lua`、`video/`、`tools/`
- 手順と方針: `PLAY.md`、`DIRECTION.md` の「次にやってほしいこと」、`NOTES.md`（計画と経緯）
- 記録: `EPISODES.md`（各話の要約）、`LESSONS.md`（まだ直していない学び）

プレイ担当は道具を直さない。直したい所は `LESSONS.md` と報告に書いてもらい、司令塔が直す。

## 1 話が終わったら

プレイ担当からは、SendMessage で限定公開の URL・長さ・要点が届く。`logs/epNN/report.md` にも同じことが書いてある。

1. 出来上がった物を確かめる。
   - `git pull`
   - `logs/uploads/epNN.json`（限定公開であること、URL）
   - `video/out/epNN/final.mp4` の長さ（`ffprobe`）
   - `logs/epNN/report.md`（事故・改善点）
   - `logs/epNN/map.md`
2. `LESSONS.md` の項目と報告の改善点を、`PLAY.md` の手順か道具の修正に移す。移し終えた項目は消す（「済」と付けて残さない）。
   - 道具を直したら、試験用の世界で確かめる（下の「道具を試す」）。
   - `bot.lua` を直したら、次の話が始めるセーブに `tools/patch-save epNN-end` で入れる。
3. `EPISODES.md` に、その話の項目が 1 つだけあることを確かめる。項目はプレイ担当が足すので、司令塔は重ねて書かない。
4. `DIRECTION.md` の「次にやってほしいこと」に、次の話の分を下書きする。
5. commit・push してから、ユーザーに報告する。報告には URL と、直したことを入れる。

## 公開と次の話

- 公開はユーザーが動画を見てからにする。言われたら `tools/youtube-upload epNN --publish` を実行する。これで公開になり、再生リスト「factorio」にも入る。`logs/uploads/epNN.json` が書き換わるので、commit・push する。
- 次の話は、ユーザーが言ってから始める。`start_session` で、話ごとのセッション（名前は `factorio-epNN`）を `use_worktree: false` で作る。伝えることは次のとおり。
  - 読む物: `PLAY.md`・`DIRECTION.md`・`LESSONS.md`・`EPISODES.md` の一番下・前の話の `map.md`
  - 話数と、始めるセーブ（`ep(NN-1)-end`）
  - BGM: `NOTES.md` の BGM の記録で、一番前に使った曲
  - 前の話から入った道具
  - 道具は直さず報告すること。終わったら司令塔に知らせること。公開はしないこと。
- プレイ担当から道具の相談が転送されてきたら、司令塔が作る。

## 道具を試す

- サーバーが動いているか、先に確かめる（`pgrep -f "Factorio/factorio.app"`）。プレイ中なら、読むだけの確認しかしない。
- 試す時の手順:
  1. `echo none > logs/current-episode`（話のタイムラインに書き込まないため）
  2. `cd server && ./start.sh epNN-end`（`_work.zip` に写してから読むので、元のセーブは書き換わらない）。`bot.lua` を直したなら、先に `tools/patch-save epNN-end`
  3. 試す
  4. `python3 bot/act.py stop`（セーブしてから止める。`/quit` だけではセーブが残らないことがあった）
  5. `rm -rf logs/none camera/write/script-output/frames/none`
  6. `git checkout logs/current-episode`
- `--new` では起こさない（世界が消える）。
- `r.lua` で送る Lua（`HUD_LUA`、`map.lua` など）に `--` コメントを書かない。改行が空白に変わり、それより後ろが全部コメントになる。

## 気をつけること

- `assets/`（つむぎの素材・BGM）は commit しない。
- `server/rcon-password` と `secrets/` の中身を表示しない。
- 公開・動画の削除は、ユーザーの承認を得てからにする。限定公開で上げるのは、プレイ担当に任せてよい。
- 容量が足りなくなったら、commit しない出力（`logs/epNN` の大きい物、`camera/.../frames/epNN`、`video/out/epNN` など）を `/Volumes/文書/auto-factorio` に移す。移すのは、ユーザーに言われた時だけにする。
