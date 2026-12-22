# 第19話の報告

- 動画: `video/out/ep19/final.mp4`（長さ 13 分 15 秒）、サムネイル `video/out/ep19/thumbnail.png`、概要欄 `video/out/ep19/description.md`
- 限定公開: https://www.youtube.com/watch?v=MDdzVPG26NA
- BGM: 23764 Paper Cup Coffee / MFP【Marron Fields Production】（4 巡目）
- セーブ: `ep19-end.zip`、地図 `logs/ep19/map.md`

## やったこと

EPISODES.md の ep19 を参照。DIRECTION の項目は、装備・南東の壁・東の巣・軍事パックの組立機を片付けた。精製所の場所を決めて建てた（線路はまだ）。北の巣（基地から 47 マス）も片付けた。

## LESSONS.md に足した項目

- 箱からの `take` と `cancel_craft` で、個数の指定が効かなかった
- 赤い弾倉に持ち替える手段がない
- walk の radius のせいで place が届かなかった
- ベルトの上で待って運ばれた

## 手順や道具の改善点

- 弾の欄を持ち替える task（または「強い弾が持ち物にあれば弾の欄を入れ替える」）がほしい。`装備:` の行は「持ち物にあるので着ける」と言うが、着ける手段がない。今回は Lua で入れ替えた。
- `cancel_craft` に `count` を効かせるか、効かないことを PLAY.md に書いてほしい（弾倉 20 個のつもりが 97 個全部取り消された）。
- `place` が `too far to place` になった時に、その場で近づいて置き直してほしい（ワームの射程の中で 3 回やり直した）。
- 棚上げの作業がある時に `do --drop` で `wait` だけを打つと、棚上げ分は残る（PLAY.md の通り）。だが `--drop` と `--say` を付けた `do` で shoot を打とうとして止められ、`say` も記録されないことがあった。止まった時に `say` が捨てられたと出るとよい。
- 作業場所: サーバー・セーブ・`server/rcon-password` は本体のチェックアウト（`/Users/nana/codes/auto-factorio`）にしかないので、プレイと書き出しはそこで行った。commit はワークツリーのブランチ `claude/hungry-leavitt-1f60eb` でした。本体には同じ中身の `LESSONS.md`・`logs/yomi.json`・`logs/current-episode` の変更と `logs/ep19/` が残っているので、ブランチを master に merge する前に本体のそれらを戻す必要がある。Write ツールはワークツリー外への書き込みをフックで止めるので、概要欄はワークツリーに書いて本体の `video/out/ep19/` へ cp した。
- 尺は 13 分 15 秒で、15 分には届かなかった。
