# auto-factorio

Claude が Factorio を自分でプレイし、実況動画にして YouTube に上げるプロジェクト。
プレイの判断も、セリフも、動画づくりも Claude がやる。人間は方針に口を出す。

動画: https://www.youtube.com/playlist?list=PLOh-Dlg3J0u0

## しくみ

1. Claude が `bot/act.py` で「歩く・掘る・置く」などの作業を積む。RCON でシナリオの `bot.lua` に届き、ゲームの中のキャラクターが動く。
2. カメラ役の Factorio が、その様子を画像に撮る。
3. 操作の前に録ったセリフを VOICEVOX で読み上げ、画像・字幕・立ち絵と合わせて動画にする。
4. YouTube に限定公開で上げ、人間が見てから公開する。

1 話ごとに別の Claude がプレイし、全体を見る司令塔の Claude が、道具と方針を直していく。

## 読む物

- `EPISODES.md`: 各話でやったこと
- `DIRECTION.md`: 次にやること（人間の要望もここに入る）
- `PLAY.md`: プレイ担当の手順
- `TOUR.md`: 番外編の工場ツアーの手順
- `COMMANDER.md`: 司令塔の手順
- `LESSONS.md`: つまずいた点のうち、まだ道具や手順に移していない物
- `NOTES.md`: 作業の記録
- `logs/epNN/`: 各話のセリフと操作の記録、工場の地図、報告

## 動かすには

自分用に作った物で、ほかの環境では試していない。

- macOS
- Factorio 2.1（Space Age、Steam 版）
- VOICEVOX、ffmpeg、Python、Ruby、Swift

そのままでは動かない所がある。

- `server/config.ini` と `camera/config.ini` の `write-data` は、自分の場所に書き換える。
- 立ち絵と BGM は再配布できないので入っていない。用意のしかたは `NOTES.md` にある。
- YouTube へ上げるには、Google Cloud で作った OAuth クライアントを `secrets/youtube/client_secret.json` に置き、`tools/youtube-auth` で許可する。上げた動画を公開にするには、「factorio」という名前の再生リストも要る。

## クレジット

- 音声: VOICEVOX:春日部つむぎ
- 立ち絵: 春日部つむぎ立ち絵（公式）
- BGM: OpenTracks

Factorio は Wube Software の作品で、このリポジトリは非公式の物。

## ライセンス

[MIT](LICENSE)。立ち絵・BGM・Factorio 本体は対象に含まない。
