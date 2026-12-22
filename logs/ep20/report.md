# 第20話の報告

- 動画: `video/out/ep20/final.mp4`（長さ 13 分 05 秒）、サムネイル `video/out/ep20/thumbnail.png`、概要欄 `video/out/ep20/description.md`
- 限定公開: https://www.youtube.com/watch?v=6sxFDp6gXr4
- BGM: 21564 無機質な工場マップで流れていそうなBGM / Masuo（4 巡目）
- セーブ: `ep20-end.zip`、地図 `logs/ep20/map.md`

## やったこと

EPISODES.md の ep20 を参照。DIRECTION の項目のうち、軍事パックの量産と研究所への配達（ベルト）、精製所と油田の壁は片付けた。線路はレールが置けず進んでいない。

## LESSONS.md に足した項目

- ワーム 3 匹の射程が重なる所へ歩いて入り、倒れた
- place の自動の近づき直しが、ワームのそばで unsafe を守らない
- レールが place で置けない
- 地図の「2 種類以上が来る車線」が、分配器のフィルターを見ていない
- グレネードの組立機は、インサーター 1 本では材料が追いつかない
- タレットを撤去すると中の弾は持ち物に戻る
- 研究所の南の通り道 (x=31) は、数珠つなぎを壊さずには開けられない

## 手順や道具の改善点

- 線路を敷く task がほしい（最優先。次の話の DIRECTION は線路なので、これがないと進まない）。
- map の上流たどりで、分配器のフィルターと出口の優先を考えてほしい。
- place の近づき直しに `unsafe` を引き継いでほしい。
- 分配器のフィルターと出口の優先を設定する task がほしい（今回は Lua で設定した）。
- 作業場所: プレイと書き出し・アップロードは本体（`/Users/nana/codes/auto-factorio`、master）で行った。本体の tools は master の版なので、`logs/ep20/crafted.md` は作られていない。記録は worktree のブランチ `claude/hungry-leavitt-1f60eb` で commit した。本体には `logs/current-episode`（ep20）と `logs/ep20/`（map.md・timeline.jsonl）が同じ中身で残っている。`logs/uploads/ep20.json` は本体の master で commit した。
- 尺は 13 分 05 秒で、15 分には届かなかった。
