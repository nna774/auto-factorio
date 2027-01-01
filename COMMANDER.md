# COMMANDER.md（司令塔のセッションがやること）

司令塔は、道具と手順を受け持つセッションである。1 話ごとのプレイと動画づくりは、話ごとのプレイ担当セッションがやる。
司令塔は各話を振り返り、そこで出た学びを道具と手順に移す。そのうえで次の話を始める。

司令塔は、ユーザーがデスクトップアプリから自分で開いたセッションにする。ほかのセッションから立てられたセッションは、話ごとのセッションを `start_session` で作れない。

## 受け持つもの

- 道具: `bot/`（`act.py`・`map.lua`・`factory_map.py`）、`server/write/scenarios/claude-freeplay/bot.lua`、`video/`、`tools/`
- 手順と方針: `PLAY.md`（毎回要る決まりだけ。15KB くらいに保つ）と `play/`（仕事ごとの細かい手順。プレイ担当はその仕事の前だけ読む）、`DIRECTION.md` の「次にやってほしいこと」、`NOTES.md`（計画と経緯）
- 知識: `KNOWLEDGE.md`（この工場に限らないゲームの知識。ユーザーから。数はゲームから引いて確かめる。`PLAY.md` には手順だけを書く）
- 記録: `EPISODES.md`（各話の要約）、`LESSONS.md`（まだ直していない学び）、`BACKLOG.md`（道具と動画のあとまわしの一覧）

プレイ担当は道具を直さない。直したい所は `LESSONS.md` と報告に書いてもらい、司令塔が直す。

## 工場ツアー

工場を見て回る番外編を、だいたい 25 話ごとに撮る（ユーザーから。第 25 話の後が `tour01`、次は第 50 話の後が目安）。近づいたら、撮るかをユーザーに聞く。
プレイ担当には `TOUR.md` を渡す。世界は `epNN-end` を見るだけで、次の話も同じ `epNN-end` から始める。

## 1 話が終わったら

プレイ担当からは、SendMessage で限定公開の URL・長さ・要点が届く。`logs/epNN/report.md` にも同じことが書いてある。

1. 出来上がった物を確かめる。
   - `git pull`
   - `logs/uploads/epNN.json`（限定公開であること、URL）
   - `video/out/epNN/final.mp4` の長さ（`ffprobe`）
   - `logs/epNN/report.md`（事故・改善点）
   - `logs/epNN/map.md`
   - `logs/epNN/crafted.md`（手作業クラフトの品ごとの数。下の 4 で使う）
   - `logs/epNN/timeline.jsonl` の `"event": "lua"`（プレイ担当が `act.py lua` で直接書いた Lua）。何度も書いている形（範囲の建物の一覧、置ける場所の探索、`guard` の切り替えなど）や、道具でできないから Lua で済ませた操作は、`act.py` のコマンドか bot.lua の task にする候補としてユーザーに挙げる。
2. `LESSONS.md` の項目と報告の改善点を、`play/` の手順か道具の修正に移す（毎回要る決まりだけ `PLAY.md` へ。足したら、どこかを削る。数を書く時は、いつ・どの条件の数かを添えるか、道具に計算させる。ユーザーから）。ほかの工場でも同じことが言える知識は `KNOWLEDGE.md` に移す。移し終えた項目は消す（「済」と付けて残さない）。
   - `tools/played-commands <記録.jsonl>` で、プレイ担当が自分で書いた Lua と Python も見る（ユーザーから）。報告に書かれない工夫がここに出る。2 回以上書いた物は `act.py` の道具にする。記録が読めない時は iCloud に退避されているので、scratchpad へ `cp` してから読む。
   - 道具を直したら、試験用の世界で確かめる（下の「道具を試す」）。
   - `bot.lua` を直したら、次の話が始めるセーブに `tools/patch-save epNN-end` で入れる。
3. `EPISODES.md` に、その話の項目が 1 つだけあることを確かめる。項目はプレイ担当が足すので、司令塔は重ねて書かない。
4. `DIRECTION.md` の「次にやってほしいこと」に、次の話の分を下書きする。話数の付いていない項目（急がないが忘れないこと、など）は、片付くまで消さずに残す。
   - 前の話の「直していない物」（`EPISODES.md`）で、まだ残っている物も書き移す。
   - 道具や動画のあとまわしは `BACKLOG.md` に書く。片付いた物はそこから消す。会話の中だけに置かない（司令塔のセッションが替わると消える）。
   - `logs/epNN/crafted.md` で手作業クラフトの多かった物（弾倉・ベルト・インサーター・電柱など）は、「（第 NN 話）手で多く作っていた X・Y を作りためる」という項目にする。すでにどこかの組立機で作っている物は、その出口に盗み箱を付ける。どこでも作っていない物は、組立機と箱を置く。今どこで作っているかは `map` の組立機の欄で見て、項目に場所を書く。
5. commit・push してから、ユーザーに報告する。報告には URL と、直したことを入れる。

## 公開と次の話

- 公開はユーザーが動画を見てからにする。言われたら `tools/youtube-upload epNN --publish` を実行する。これで公開になり、再生リスト「factorio」にも入る。`logs/uploads/epNN.json` が書き換わるので、commit・push する。
- 各話の終わりのセーブは、外のディスクの `saves/` にも写す（ユーザーから）。`tools/finish-episode` の終わりに自動で写る。話が終わった時と `tools/patch-save` の後に、司令塔も `tools/backup-saves` を打って、新しい `epNN-end` が入ったのを確かめる。
- 公開した話は、**完成品（`final.mp4`・サムネイル・概要欄）だけを外のディスクに残し、撮影素材と書き出しの途中の物は消す**（ユーザーから）。`tools/archive-frames epNN` で、写しを確かめてから手元と外の両方を片付ける。もう書き出し直せなくなるので、YouTube の処理が終わったのを見てから、裏で流す。次のプレイ担当が読む概要欄の見本は、先に `video/out/description-sample.md` へ写しておく。まだ公開していない話は、道具が断る。
  - 公開が遅れている話は、ユーザーが「このまま上げる」と決めたら `tools/archive-frames epNN --keep-final` で、素材を先に外へ移せる。上げるのに要る物は手元に残る。公開した後に `--keep-final` なしで打つと、外へ移した素材も消える。
- 次の話は、ユーザーが言ってから始める。`start_session` で、話ごとのセッション（名前は `factorio-epNN`）を `initiation: user_asked`・`context: fresh`・`use_worktree: false` で作る。effort はユーザーの指示に従う（第 15 話の medium は動画 1 分あたりのトークンが減らなかった。尺が縮んだのは「トークンを抑える回」という指示の受け取り方のせいかもしれず、effort の影響かは分かっていない。第 17 話も medium）。伝えることは次のとおり。
  - 読む物: `PLAY.md` の「始める前に」の通り、と書く（`play/` と `LESSONS.md` の全文は読ませない）
  - 話数と、始めるセーブ（`ep(NN-1)-end`）
  - BGM: `NOTES.md` の BGM の記録で、一番前に使った曲
  - 前の話から入った道具
  - YouTube の上限で上がらなかった話は、プレイ担当が `--no-upload` で final.mp4 まで作って終える。司令塔は半日ほど空けて 1 回試し、上がっていない話を古い順に `tools/youtube-upload epNN` で限定公開に上げ、`logs/uploads/epNN.json` をコミットしてからユーザーに URL を伝える。`uploadLimitExceeded` はチャンネルごとの本数制限で、Google Cloud の割り当ての画面には出ず、しばらくたつと戻る（第 30 話は 02:30 頃に断られ、13:30 頃に通った）。上がっていない話は `video/out/epNN/final.mp4` があって `logs/uploads/epNN.json` がない話。
  - YouTube Data API の割り当ては、1 日に約 160 本上げられるまで増えている（2026-12-22、ユーザーから）。API の割り当てを気にして話数や上げる時間を絞らなくてよい。
  - 尺は 15 分前後を目指し、トークンを抑えるために尺を削らないこと。後始末は `tools/finish-episode epNN <BGM>` を裏で 1 回流すこと。
  - 道具は直さず報告すること。終わったら司令塔に知らせること。公開はしないこと。
- 司令塔のセッションが worktree で動いていると、`cwd` に本体を指定しても、プレイ担当の Write ツールはその worktree の外へ書けない（フックで止まる）。第 19 話では、プレイとセーブ・書き出しは本体で、記録（`EPISODES.md`・`LESSONS.md`・`logs/epNN/` など）とコミットは worktree のブランチでされ、本体に同じ中身の変更が残った。そうなったら、本体の変更がブランチのコミットと同じ中身か `cmp` で確かめてから本体のほうを戻し、ブランチを master にマージする。`logs/uploads/epNN.json` は本体にしかできないので、本体でコミットする。
- `DIRECTION.md` と brief には、プレイヤーが知りえない情報を書かない。座標や場所は、これまでの話で地図に表示済みの物だけにする（第 16 話で、マップ生成の値から調べた原油の場所を書いてしまい、撮り直した）。不具合の切り分けで生成を調べるのはよいが、結果は「生成は正常」程度にとどめる。
- プレイ担当から道具の相談が転送されてきたら、司令塔が作る。

- `start_session` は、ユーザーの言葉で始まった番でしか通らない。ユーザーが Remote Control で話している時は `cwd` を付けると断られるので、付けない。先に「brief を待て」とだけ書いて起こし、`SendMessage` で brief を送り、`get_session` でモデルが `claude-opus-5-6` かを見る。brief には、作業場所は本体だけだと書く。
- 上げた動画を直して差し替える時は、`--replace`（先に消す）を使わない。`logs/uploads/epNN.json` をよけて新しい物を上げ、公開して開けるのを確かめてから、ユーザーの承認を得て古い物を消す。

## ローカルのモデルに遊ばせる（`local/play.py`）

ユーザーの別の Mac で動く gpt-oss:20b（文脈 32k）に、つむぎの第 1 話と同じ地図で、何もない所から遊ばせて比べる（2026-12-24、ユーザーから。第 32 話の続きから遊ばせる案は、工場が大きすぎて小さなモデルに向かないのでやめた）。始まりのセーブは 2 組目の `oss-start`。作り直す時は `server/start.sh --new 2184998104`（2 組目だけで使う）で起こし、カメラをつないでから、開始地点のまわり 200 マスを `force.chart` で表示して保存する（普通に始めた時に見えている範囲）。話の名前は `oss01` のように付け、普通の話とは別に残す。話し手はずんだもん（つむぎの話と聞き分けられるように、ユーザーから）。声・立ち絵・クレジットは、話の名前が `oss` で始まると `video/cast.py` で切り替わる。立ち絵は坂本アヒル氏の V3.2（https://seiga.nicovideo.jp/seiga/im11206626）を `assets/zundamon/` に展開し、`video/psd_extract.py` → `video/tachie.py zundamon` で作る。概要欄に「VOICEVOX:ずんだもん」を書き、公開の前にセリフを全部読んで、東北ずん子・ずんだもんプロジェクトのガイドライン（https://zunko.jp/guideline.html）に触れる物がないか見る。

1. Ollama が `http://127.0.0.1:11434` に見えることを確かめる（`curl -s http://127.0.0.1:11434/api/tags`）。
2. ワークツリーで、下の「2 組目を立てる」のとおりにサーバーとカメラを起こす。本編の撮影と同時に進められる。`logs/current-episode` を `oss01` にし、`oss-start` で起こして `act.py camera` を打つ。
3. 同じワークツリーで `python3 -u local/play.py oss01 --direction local/direction-start.md --minutes 9 > logs/oss01/out.txt 2>&1` を裏で流す（1 手 30〜100 秒、返事を待つ時間は合計 7 時間まで。`--hours` で変えられる）。止まったら同じコマンドで続きから始まる。
4. 終わると地図と `oss01-end` のセーブができる。gpt-oss のセリフは崩れていても原文のまま使い、最後に、つむぎがプレイを評価する場面を足す（どちらもユーザーから）。`timeline.jsonl` の `say` に `"who": "tsumugi"` と、話す物が写ったコマの `"frame": "frames/oss01/<tick>.jpg"` を書く。サムネイル・概要欄を用意して `tools/finish-episode oss01 <BGM> --no-upload`。やり取りは `logs/oss01/local.jsonl`、トークンは `usage.jsonl`。
5. ほかのモデルに遊ばせる時は、話の名前をモデルの名前から付ける（`qwen01` など。ユーザーから）。`--model` に Ollama の名前を渡し、最初のあいさつを `local/play.py` の `OPENINGS` に足す。ずんだもんの声にする名前は `video/cast.py` と `bot/act.py` の `NAME` に並べる。
6. 比べる物: 同じ品の 1 分の数、研究、建てた物、失敗した操作の割合、死んだ回数、トークン、動画。渡す手順と道具が違うので、モデルだけの比較ではない。

## 道具を試す

- worktree から試す時は `tools/test-save epNN-end` で試験用の世界を worktree に作り、2 組目として起こす。終わったら `test-x.zip` を消す。

- サーバーが動いているか、先に確かめる（`lsof -nP -iTCP:27015 -sTCP:LISTEN` に行が出れば動いている。oss32 は別の組（RCON 27016）で同時に動くことがあるので、プロセスの名前では見分けられない。`pkill` で factorio をまとめて止めない。`pgrep -fl` は引数に RCON のパスワードが出るので使わない）。プレイ中なら、読むだけの確認しかしない。
- 試す時の手順:
  1. `echo none > logs/current-episode`（話のタイムラインに書き込まないため）
  2. `cd server && ./start.sh epNN-end`（`_work.zip` に写してから読むので、元のセーブは書き換わらない）。`bot.lua` を直したなら、先に `tools/patch-save epNN-end`
  3. 試す
  4. `python3 bot/act.py stop`（セーブしてから止める。`/quit` だけではセーブが残らないことがあった）
  5. `rm -rf logs/none camera/write/script-output/frames/none`
  6. `git checkout logs/current-episode`
- 2 組目を立てる（本編の撮影中に試す・別の話を撮る時）: サーバー・カメラ・`act.py` は、どれも自分のフォルダーの `write/` と `logs/` を使うので、ワークツリーごとに分かれる。
  1. `server/rcon-password` を本体の物へのシンボリックリンクにする（中身は表示しない）
  2. `echo "27016 34198" > server/ports`（RCON とゲームのポート。無ければ本体と同じ 27015 と 34197 になる）
  3. 本体の `server/write/mods`、`camera/write/mods`、`camera/write/player-data.json` を写す（`player-data.json` が無いと、カメラの名前が `camera` にならない）。始めるセーブも `server/write/saves/` に写す
  4. `server/start.sh <セーブ>`、続けて `camera/start.sh`。`logs/current-episode` もワークツリーの物を書き換える
  5. 撮った絵はワークツリーの `camera/write/` にある。ワークツリーを消す前に、残す物を本体へ移す
- `--new` では起こさない（世界が消える）。
- ゲームの時間は `do` の task が動いている間だけ進む（それ以外は止まっている）。時間が要る確かめ（地図の記録、燃料の減りなど）は `do '[{"type":"wait","ticks":180}]'` で進める。
- `r.lua` で送る Lua（`HUD_LUA`、`map.lua` など）に `--` コメントを書かない。改行が空白に変わり、それより後ろが全部コメントになる。

## 気をつけること

- `assets/`（つむぎの素材・BGM）は commit しない。
- `server/rcon-password` と `secrets/` の中身を表示しない。
- 公開・動画の削除は、ユーザーの承認を得てからにする。限定公開で上げるのは、プレイ担当に任せてよい。
- それでも容量が足りなくなったら、commit しない出力（`logs/epNN` の大きい物など）を `/Volumes/文書/auto-factorio` に移す。移すのは、ユーザーに言われた時だけにする。
