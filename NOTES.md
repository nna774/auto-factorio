# auto-factorio

Claude が Factorio をプレイし、「何を考えてプレイしているか」を字幕＋読み上げ音声つきの実況動画にする計画。
目的は「人のサクサクプレイを見たい」。

## 方針

- 画面操作（スクショ→クリック）ではやらない。1手に数秒〜十数秒かかり、テンポが壊滅するため。
- Factorio を RCON 付きで起動し、Lua/Python 経由でキャラクターを操作する。
  - 単位は「歩く・掘る・置く・クラフトする」程度の行動。
  - 先行事例: Factorio Learning Environment（LLM に Factorio を遊ばせる研究用環境。RCON + Python API）。
- 思考中はゲームを停止し、決定したらまとめて進める。思考時間は映像に入らないので、動画はサクサク進む。
- 各行動に「なぜそれをするか」の短い独白を残す（例:「鉄板が詰まっている。炉が足りない。2列増やす」）。これがそのまま台本になる。

## 動画化パイプライン

1. 映像: ゲーム内スクショ（`game.take_screenshot`）を一定間隔で撮ってつなぐ。または画面録画。
2. 音声: macOS `say`（日本語音声 Kyoko など）で台本を読み上げる。
3. 字幕: 台本とタイムスタンプから SRT を生成する。
4. ffmpeg で映像・音声・字幕を合成する（字幕は焼き込み）。

ffmpeg（/opt/homebrew/bin）と `say` はインストール済み。

## 制約・方針メモ

- コンソールコマンドを使うので実績は無効になる。
- テレポートなどの「神の手」は使わない。正規の手順（歩く・手掘り・クラフト）でプレイする。
- 想定できる範囲: 手掘りの序盤 → 自動化 → 研究 → 緑基板の量産あたり。大規模工場の最適化は人間の熟練者に劣る。迷走も実況の見どころとして扱う。
- 最初の仕組み作りが一番重い。

## 進め方

1. まず 5〜10 分程度の試作を 1 本作り、テンポと実況の雰囲気を確認する。
2. 問題なければ尺を伸ばす。

## 状況

- 2026-12-19: Factorio 本体を再インストール中（設定・セーブデータは ~/Library/Application Support/factorio に残っている）。

## キャラクター・音声（2026-12-19 決定）

- 音声は VOICEVOX（Mac で動く・ローカル API で自動化しやすい・無料）。結月ゆかり（A.I.VOICE）は有料かつ Windows 専用なので見送り。
- キャラクターは四国めたん。YouTube で収益化しても問題ない状態にしておく（伸びた時にそのまま行けるように）。
  - 音声: 概要欄などに「VOICEVOX:四国めたん」とクレジットすれば商用可、という情報（二次情報。公式規約で要確認）。
  - 立ち絵候補: りょうご式 四国めたん https://seiga.nicovideo.jp/seiga/im11038241
    - 非公式まとめ（https://scrapbox.io/Tsut-ps/音声合成キャラクター立ち絵規約一覧）で収益化 OK 扱い。配布ページの規約で要確認。
  - キャラクター自体のガイドライン（東北ずん子プロジェクト側）も要確認。
- 立ち絵は差分レイヤー入り PSD を想定。口パク（音量連動）・瞬き・台詞ごとの表情切替を自作して合成する。

## キャラクター: 春日部つむぎに決定（2026-12-19。四国めたん案から変更）

公式 FAQ https://tsumugi-official.studio.site/rule2 より:
- VOICEVOX「春日部つむぎ」・公式立ち絵・公式 Live2D を使った動画は、動画投稿サービスで収益化可能。
- 公式立ち絵は PSDtool 向けの PSD（レイヤー差分つき）→ 口パク・瞬きの自作合成に向く。
- キャライメージの改変も「大丈夫」と明記。
- 禁止: 誹謗中傷、第三者に不快感、権利侵害、特定の思想・団体に関係するもの 等。
- 公式発信と誤解されない表現にする。
- 音声規約（https://tsumugi-official.studio.site/rule）: 商用・非商用可。クレジット「VOICEVOX:春日部つむぎ」を動画内か概要欄に。VOICEVOX 本体の規約も守る。二次配布・自作発言は禁止。
- 公式立ち絵規約: BOOTH 配布。商用は映像とサムネイルに限る。加筆・加工可（つむぎと分からない改変は不可）。同梱 readme も要確認。

## 画面表示（HUD）（2026-12-19 追加）

実況動画感を出すため、画面にプレイ時間・現在の目標・使ったトークン数を出す。
- `logs/timeline.jsonl`: `act.py` が実時刻とゲーム tick の対応を記録する（`do` / `done` / `goal` イベント）。目標は `act.py goal '<text>'` で更新。
- トークン数: Claude Code のセッション記録（`~/.claude/projects/-Users-nana-codes-auto-factorio/<session>.jsonl`）の各メッセージに `usage` とタイムスタンプがある。実時刻で timeline と突き合わせ、各場面時点の累計を出す。
- プレイ時間はゲーム内時間（tick / 60）。思考中はゲームが止まっているので、実時間とは別に「考えていた時間」も出すと面白いかもしれない。
- 合成は動画化パート（ffmpeg の drawtext か Python で描画）でやる。

## 録画（TODO）

- これまでのプレイは録画していない。
- 案: 観戦用クライアント（`camera/start.sh`、ユーザー名 camera）をサーバーに参加させ、`act.py` の待ちループ中に `game.take_screenshot{player="camera", position=キャラ位置, ...}` を一定 tick ごとに撃って連番画像を作る。
- Steam 版は通常起動だと Steam 経由に再起動されて引数が消える → `SteamAppId=427520 SteamGameId=427520` を環境変数で渡すと回避できた（camera/start.sh）。
- 参加後、カメラのプレイヤー（index 1）を spectator にし、`p.centered_on = ボットのキャラ` で追従させる。freeplay が作るカメラ側のキャラクターは消す。
- 2026-12-19: カメラ画面でプレイが映るのを確認。連番スクショ化は未実装。
- ゲーム内 HUD: `act.py` が操作中 0.5 秒ごとにカメラ役プレイヤーの画面へ「目標・今の行動・持ち物」の窓を描く（`update_hud`）。日本語も表示 OK（2026-12-19 確認）。

## 動画化パイプライン（2026-12-19 試作が通った）

1. プレイ中: `act.py say '<ナレーション>'` で場面を区切る。ゲームが動いている間は `bot.lua` が 8 tick おきにカメラ役クライアントへ `game.take_screenshot`（show_gui つき）を撃ち、`camera/write/script-output/frames/<ep>/<tick>.jpg` に溜める（第 12 話までは `act.py` の待ちループから撃っていて、RCON の往復で 28 tick おきの PNG になっていた）。
2. `python3 video/make_video.py` で書き出し（`video/out/episode.mp4`）。
   - 場面ごとに「ナレーション部（場面開始の静止画＋字幕＋VOICEVOX 音声）」→「操作部（スクショを 4 倍速でつなぐ。第 12 話までは 8 倍速）」。第 13 話からは、話している間もその後の操作のコマを流す（live。`--still` で第 12 話までの静止画の形）。
   - 字幕・右上の表示（プレイ時間・トークン・目標）・クレジットは `bin/textpng`（`video/textpng.swift` を swiftc でビルド）で透明 PNG に描いて ffmpeg で重ねる。Homebrew の ffmpeg に drawtext / subtitles が無いため。
   - トークン数はセッション記録の usage を実時刻で累計。
- スクショの明るさ: 夜は daytime を 0.32 で頭打ちにして「少し暗い」程度に（ユーザー希望。真っ暗は見づらい）。
- 課題: スクショ間隔が RCON の往復で 15〜20 tick に落ちる。立ち絵（つむぎ公式 PSD）は未導入。

## 1本の定義（2026-12-19 ユーザー希望）

- 完成品は 1 本 10〜20 分の動画。
- 1 本の中で目標をいくつかこなし、尺が 10〜20 分に届いて区切りのいいところで締める（目標 1 つ＝1 本ではない。例: 第 1 話は「最初の研究」だけだと約 5 分なので、その先の目標も続けて撮る）。
- 撮影は続けて行い、あとで全体を書き出し直すか、書き出し済み動画を ffmpeg の concat でつなぐ。
- 尺はスクショと考え（ナレーション）の積み重ね: ナレーション部（音声の長さ）＋操作部（ゲーム内時間 ÷ 4 倍速）。十分プレイすれば自然にその尺になる。
- 1 本ごとに用意するもの:
  - タイトル（その回でやったことが分かるもの）
  - サムネイル（その回の見せ場の画面＋つむぎ立ち絵＋タイトル文字）
  - 概要欄用の「今回やったこと」まとめ（クレジット「VOICEVOX:春日部つむぎ」も入れる）

## 立ち絵（2026-12-19）

- 素材: BOOTH 公式「春日部つむぎ立ち絵_公式_v2.0.zip」（無料 DL）。`assets/tsumugi/` に展開。readme の条件: 動画・サムネは商用可、二次配布禁止 → assets は公開リポジトリに入れない。
- `video/psd_extract.py`: PSD を外部ライブラリなしで分解して部品 PNG に（`assets/tsumugi/parts/`）。
- `video/tachie.py` + `bin/compose`（`video/compose.swift`）: 目（普通/綴じ）× 口（綴じにこ/う/あ）の差分を上半身で合成（`assets/tsumugi/frames/`）。
- `make_video.py`: ナレーション音量で口パク、2.5〜5 秒おきに瞬き。右下に配置し、字幕は立ち絵を避けて左寄せ。

## 書き出しの部品キャッシュ（2026-12-19）

- `make_video.py` の部品（場面ごとの wav・ナレーション部 `s###_a.mp4`・操作部 `s###_b.mp4`）は `work/` に残し、鍵（`*.key`）が同じなら使い回す。
- 鍵は部品の種類ごとに自動で決まる: 部品を作る lambda から呼ばれるこのファイルの関数のソース、そこから参照する定数、`bin/textpng`・立ち絵などのファイルの中身、lambda が閉じ込めた変数の値、前段の部品（ナレーション部なら wav）の中身。手で版を上げる必要はない。
- なので操作部だけの関数（`action_clip`・`frame_durations`・`SPEED` など）を直しても TTS とナレーション部は作り直さない。`overlay_png`・`tachie_list` のような共有部分を直すと両方作り直す。`tts` を直すと wav が変わり、その場面のナレーション部も作り直す。
- 最後の行に `tts N, say N, act N` と種類別の作り直し数が出る。想定より多い・少ない時はここを見る。
- 読みの辞書 `logs/yomi.json` は置き換え後の文が鍵に入る。ffmpeg の版は鍵に入らない。

## 既知の問題: クラフト条件の技術が解禁されない（2026-12-19）

- 2.x の序盤技術は「X をクラフトする」条件（research_trigger: craft-item）で解禁される。ボットのキャラクターはプレイヤー不在なので、手作業クラフトが数えられない（例: 研究所をクラフトしても automation-science-pack が解禁されない）。かまどで作った鉄板・銅板の条件は通る。
- 試運転セーブでは条件を満たした後に手動で researched = true にした。
- 新セーブ前に bot.lua 側で、craft タスク完了時に craft-item 条件の技術を判定して解禁する処理を入れる。

## 役割分担（2026-12-19 決定）

- 1 話ごとに、プレイ担当の別セッションを立てる。渡すのは `PLAY.md`（手順。Claude が保守する）。ユーザーは `DIRECTION.md`（方針）を書き換えて介入する。
- ユーザーはプレイ中にほぼ口を挟まない。
- この `NOTES.md` は道具・動画作り担当の Claude が、何か決まったり分かったりしたら随時書き換える作業記録。

## リポジトリに入れていないもの（2026-12-19）

- `assets/`（つむぎ立ち絵。再配布禁止）: `~/Downloads/春日部つむぎ立ち絵_公式_v2.0.zip` を展開し、`video/psd_extract.py` → `video/tachie.py` で作り直す。
- `bin/`: `swiftc -O video/textpng.swift -o bin/textpng`、`swiftc -O video/compose.swift -o bin/compose`。
- `server/rcon-password`: ランダムな hex を書いて chmod 600。
- `camera/write/player-data.json`: ユーザー名を camera にしている。
- `server/write/` はシナリオ以外（セーブ・ログ）を入れない。セーブは `server/write/saves/`。

## セーブ（2026-12-19）

- 第1話の終わりを `server/write/saves/ep01-end.zip` に保存してサーバーとカメラを止めた。`./server/start.sh`（`--start-server-load-latest`）は一番新しいセーブから再開するので、第2話はここから続く。

## アルトモードと、第1話のかまど側インサーター（2026-12-19）

- 第 2 話から、スクショを `show_entity_info=true`（アルトモード）で撮る。組立機のレシピ・箱の中身・ベルトの向きが写る。
- 試し撮りで、第 1 話の鉄ラインのかまど側バーナーインサーター 5 個（x=25.5）が逆向きと分かった。かまどから鉄板をベルトに出していて、かまどには石炭が入っていない（動画の「かまどにも石炭が入り始めた」は誤り）。ゲーム内は直さず、第 2 話の冒頭で気づいて直す場面にする。

## BGM（2026-12-19）

- OpenTracks（旧 DOVA-SYNDROME）の曲を使う。背景音楽なら商用でも無料、クレジットは原則不要（概要欄には書く）。ライセンス: https://opentracks.com/help/articles/license/
- 候補 6 曲を `assets/bgm/<id>.mp3` に落とした（git に入れない）。曲名・作曲者・版の一覧は `video/bgm-tracks.json`。23764 Paper Cup Coffee（ループ版）/ 23499 Serene Sunlit（ループ版）/ 24105 Dappled Afternoon（サックス抜き）/ 22597 のんびりな時間 / 6877 ピコピコチップチューン日和 / 21564 無機質な工場マップで流れていそうなBGM。
- `video/bgm.py` で書き出し後の動画に重ねる。ループ・音量揃え（-28 LUFS）・ナレーション中のダッキング・頭と終わりのフェード。

### BGM の使用履歴（1 話ごとに替える）

- ep01: 23764 Paper Cup Coffee / MFP【Marron Fields Production】
- ep02: 21564 無機質な工場マップで流れていそうなBGM / Masuo
- ep03: 24105 Dappled Afternoon / MFP【Marron Fields Production】
- ep04: 23499 Serene Sunlit / MFP【Marron Fields Production】
- ep05: 6877 ピコピコチップチューン日和 / 今川彰人オーケストラ
- ep06: 22597 のんびりな時間 / のる
- ep07: 23764 Paper Cup Coffee / MFP【Marron Fields Production】（2 巡目）
- ep08: 21564 無機質な工場マップで流れていそうなBGM / Masuo（2 巡目）
- ep09: 24105 Dappled Afternoon / MFP【Marron Fields Production】（2 巡目）
- ep10: 23499 Serene Sunlit / MFP【Marron Fields Production】（2 巡目）
- ep11: 6877 ピコピコチップチューン日和 / 今川彰人オーケストラ（2 巡目）
- ep12: 22597 のんびりな時間 / のる（2 巡目）
- ep13: 23764 Paper Cup Coffee / MFP【Marron Fields Production】（3 巡目）
- ep14: 21564 無機質な工場マップで流れていそうなBGM / Masuo（3 巡目）
- ep15: 24105 Dappled Afternoon / MFP【Marron Fields Production】（3 巡目）
- ep16: 23499 Serene Sunlit / MFP【Marron Fields Production】（3 巡目）
- ep17: 6877 ピコピコチップチューン日和 / 今川彰人オーケストラ（3 巡目）
- ep18: 22597 のんびりな時間 / のる（3 巡目）
- ep19: 23764 Paper Cup Coffee / MFP【Marron Fields Production】（4 巡目）
- ep20: 21564 無機質な工場マップで流れていそうなBGM / Masuo（4 巡目）
- ep21: 24105 Dappled Afternoon / MFP【Marron Fields Production】（4 巡目）
- ep22: 23499 Serene Sunlit / MFP【Marron Fields Production】（4 巡目）
- ep23: 6877 ピコピコチップチューン日和 / 今川彰人オーケストラ（4 巡目）
- ep24: 22597 のんびりな時間 / のる（4 巡目）
- ep25: 23764 Paper Cup Coffee / MFP【Marron Fields Production】（5 巡目）
- tour01: 21564 無機質な工場マップで流れていそうなBGM / Masuo（5 巡目）
- ep26: 24105 Dappled Afternoon / MFP【Marron Fields Production】（5 巡目）
- ep27: 23499 Serene Sunlit / MFP【Marron Fields Production】（5 巡目）
- ep28: 6877 ピコピコチップチューン日和 / 今川彰人オーケストラ（5 巡目）
- ep29: 22597 のんびりな時間 / のる（5 巡目）
- ep30: 23764 Paper Cup Coffee / MFP【Marron Fields Production】（6 巡目）
- ep31: 21564 無機質な工場マップで流れていそうなBGM / Masuo（6 巡目）
- ep32: 24105 Dappled Afternoon / MFP【Marron Fields Production】（6 巡目）
- ep33: 23499 Serene Sunlit / MFP【Marron Fields Production】（6 巡目）
- ep34: 6877 ピコピコチップチューン日和 / 今川彰人オーケストラ（6 巡目）
- ep35: 22597 のんびりな時間 / のる（6 巡目）
- ep36: 23764 Paper Cup Coffee / MFP【Marron Fields Production】（7 巡目）
- ep37: 21564 無機質な工場マップで流れていそうなBGM / Masuo（6 巡目）
- ep38: 24105 Dappled Afternoon / MFP【Marron Fields Production】（7 巡目）
- ep39: 23499 Serene Sunlit / MFP【Marron Fields Production】（7 巡目）
- ep40: 6877 ピコピコチップチューン日和 / 今川彰人オーケストラ（7 巡目）
- ep41: 22597 のんびりな時間 / のる（7 巡目）
- ep42: 23764 Paper Cup Coffee / MFP【Marron Fields Production】（8 巡目）
- ep43: 21564 無機質な工場マップで流れていそうなBGM / Masuo（7 巡目）
- ep44: 24105 Dappled Afternoon / MFP【Marron Fields Production】（8 巡目）
- ep45: 23499 Serene Sunlit / MFP【Marron Fields Production】（8 巡目）
- ep46: 6877 ピコピコチップチューン日和 / 今川彰人オーケストラ（8 巡目）
- ep47: 22597 のんびりな時間 / のる（8 巡目）
- ep48: 23764 Paper Cup Coffee / MFP【Marron Fields Production】（8 巡目）
- ep49: 21564 無機質な工場マップで流れていそうなBGM / Masuo（8 巡目）
- ep50: 24105 Dappled Afternoon / MFP【Marron Fields Production】（9 巡目）
- ep51: 23499 Serene Sunlit / MFP【Marron Fields Production】（9 巡目）
- ep52: 22597 のんびりな時間 / のる（9 巡目）
- ep53: 23764 Paper Cup Coffee / MFP【Marron Fields Production】（9 巡目）
- ep54: 21564 無機質な工場マップで流れていそうなBGM / Masuo（9 巡目）
- ep55: 24105 Dappled Afternoon / MFP【Marron Fields Production】（10 巡目）
- ep56: 23499 Serene Sunlit / MFP【Marron Fields Production】（10 巡目）
- ep57: 6877 ピコピコチップチューン日和 / 今川彰人オーケストラ（9 巡目）
- tour02: 6877 ピコピコチップチューン日和 / 今川彰人オーケストラ（10 巡目）
- ep58: 22597 のんびりな時間 / のる（10 巡目）
- ep59: 23764 Paper Cup Coffee / MFP【Marron Fields Production】（10 巡目）
- ep60: 21564 無機質な工場マップで流れていそうなBGM / Masuo（10 巡目）
- ep61: 24105 Dappled Afternoon / MFP【Marron Fields Production】（11 巡目）
- ep62: 23499 Serene Sunlit / MFP【Marron Fields Production】（11 巡目）
- ep63: 6877 ピコピコチップチューン日和 / 今川彰人オーケストラ（11 巡目）
- ep64: 22597 のんびりな時間 / のる（11 巡目）
- ep65: 23764 Paper Cup Coffee / MFP【Marron Fields Production】（11 巡目）
- ep66: 21564 無機質な工場マップで流れていそうなBGM / Masuo（11 巡目）
- ep67: 24105 Dappled Afternoon / MFP【Marron Fields Production】（12 巡目）
- ep68: 23499 Serene Sunlit / MFP【Marron Fields Production】（12 巡目）
- ep69: 6877 ピコピコチップチューン日和 / 今川彰人オーケストラ（12 巡目）
- ep70: 22597 のんびりな時間 / のる（12 巡目）
- ep71: 23764 Paper Cup Coffee / MFP【Marron Fields Production】（12 巡目）
- ep72: 21564 無機質な工場マップで流れていそうなBGM / Masuo（12 巡目）
- ep73: 24105 Dappled Afternoon / MFP【Marron Fields Production】（13 巡目）
- ep74: 23499 Serene Sunlit / MFP【Marron Fields Production】（13 巡目）
- ep75: 6877 ピコピコチップチューン日和 / 今川彰人オーケストラ（13 巡目）
- ep76: 22597 のんびりな時間 / のる（13 巡目）
- ep77: 23764 Paper Cup Coffee / MFP【Marron Fields Production】（13 巡目）
- ep78: 21564 無機質な工場マップで流れていそうなBGM / Masuo（13 巡目）
- ep79: 24105 Dappled Afternoon / MFP【Marron Fields Production】（14 巡目）
- ep80: 23499 Serene Sunlit / MFP【Marron Fields Production】（14 巡目）
- ep81: 6877 ピコピコチップチューン日和 / 今川彰人オーケストラ（14 巡目）
- ep82: 22597 のんびりな時間 / のる（14 巡目）

## 司令塔の手順

`COMMANDER.md` にまとめた。

## コミットの署名

- このリポジトリは `git config --local commit.gpgsign false` で署名しない（2026-12-19 ユーザーの指示）。見ていない時は 1Password がロックされていて、予約やプレイのセッションのコミットが止まるため。`--no-gpg-sign` を付ける必要はない。

## 死んだ時（2026-12-19 決めた）

- 巻き戻さず、実況のネタにする。死ぬと bot.lua がその場で原点に作り直す（初期の持ち物は配らない）。持ち物は死んだ所の死体（character-corpse）に残るので、`take` に `"name":"character-corpse"` を付けて取り戻す。
- 死んだことは `act.py do` の結果に `died at ... by ...` の失敗として出る。`status` の `deaths`・`last_death` でも分かる。
- `act.py goal` を打つたびに `epNN-goal.zip` へ上書きでセーブする（目標の頭に戻る保険）。
- 2026-12-19 に試しのセーブで死なせて確かめ、ep04-end に入れた（死体が残り、持ち物を全部取り戻せた）。カメラが新しい体を追うかは、カメラを起こしていないので未確認。
- `server/start.sh` はいつも作業用の写し `_work.zip` を読む。名前付きのセーブはサーバーを止めても書き換わらない。

## ロケットの打ち上げ（2026-12-23）

- この世界は Space Age 入り（base 2.1.28）で、人工衛星はない。最初のロケットには `space-platform-starter-pack` を積み、宇宙プラットフォームを作る。
- `force.create_space_platform` を呼ぶと、パックを積んだ発射台が次の tick に自分で打ち上げる。同じ tick に `launch_rocket` も呼ぶと、パックを残したまま空で飛んだ。
- 荷物は発射台の `rocket_silo_attached_cargo_unit` に入れる（`LuaEntity.insert` は手前の枠に入り、積まずに飛ぶ）。`launch_rocket` の 2 つ目の引数のキャラは乗客で、渡すとつむぎが宇宙へ運ばれる。
- プラットフォームの上は、印（`entity-ghost`・`tile-ghost`）を置けば本体が荷物から自動で建てる。`act.py --on <名前>` は、地上の面を指す Lua をその面に向け直し、task に `on` を付けて送る。星の名前（ナウヴィス・ヴルカヌスなど）も同じ仕組みで、task の `on` には `nauvis` のような中の名前が入る。
- 地上と宇宙が切り替わる所は、同じ tick に両方の絵ができる。コマの名前は tick だけなので、切り替わりのセリフの絵は `at/` に別に撮り（timeline の `live`）、操作の最初の 1 コマは撮らない。続きのコマとつなぐので jpg にする。
- `act.py` の Lua に書いた `game.surfaces[1]` は、送る時に、つむぎが今いる星の面に置き換わる（`act.py lua` も同じ。`bot/rcon.py` を直に使う時は置き換わらない）。死んだ時は最後にいた星で作り直す。試験世界のヴルカヌスで、建てる・見る・映すと、死んだ後の作り直しを確かめた（2026-12-23）。
- 宇宙との乗り降りと飛行は `board`・`fly`・`land`（使い方は `PLAY.md`）。試験世界でナウヴィスとヴルカヌスを往復させた（2026-12-23。飛行は燃料を足し、航路の途中を飛ばした。端から端までと、小惑星への守りは試していない）。
- `launch_rocket` は荷物を持ったままのキャラも運ぶ。防具と銃だけという決まりはゲームの画面にしかないので、`board` が自分で見て断る。
- 本体に乗っているキャラは `pod.set_passenger` で移せない（エラーも出ない）。`land` はキャラの写しを作ってポッドに乗せ、元を消す。
