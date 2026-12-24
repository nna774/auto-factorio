#!/bin/zsh
# RCON 付きでローカル専用サーバーを起動する。
# サーバーは止める時に読み込んだセーブへ上書きするので、いつも作業用の写し saves/_work.zip を読む。
# 名前付きのセーブ（epNN-end など）は act.py save で作り、こうして起こしても書き換わらない。
# <セーブ名>: saves/<セーブ名>.zip を _work.zip に写して再開。引数なし: _work.zip から再開。
# --new [地図の種]: claude-freeplay シナリオで新規開始。止めると saves/claude-freeplay.zip に残る。
cd "${0:A:h}"
# 書き込み先はこのフォルダーの write/。ワークツリーごとに別の世界を同時に動かせる
mkdir -p write
print -r -- "[path]
read-data=__PATH__system-read-data__
write-data=$PWD/write" > write/config.ini
# ports があれば「RCON のポート ゲームのポート」を読む。2 組目を同時に動かす時に置く
[[ -f ports ]] && read rcon game < ports || { rcon=27015 game=34197 }
F="$HOME/Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/MacOS/factorio"
if [[ "$1" == "--new" ]]; then
  start=(--start-server-load-scenario claude-freeplay ${2:+--map-gen-seed} $2)
else
  if [[ -n "$1" ]]; then
    [[ -f "write/saves/$1.zip" ]] || { echo "write/saves/$1.zip がない" >&2; exit 1; }
    cp "write/saves/$1.zip" write/saves/_work.zip
  fi
  [[ -f write/saves/_work.zip ]] || { echo "write/saves/_work.zip がない。セーブ名を渡すこと" >&2; exit 1; }
  start=(--start-server "$PWD/write/saves/_work.zip")
fi
exec "$F" --config "$PWD/write/config.ini" "${start[@]}" \
  --server-settings "$PWD/server-settings.json" \
  --bind 127.0.0.1:$game \
  --rcon-bind 127.0.0.1:$rcon \
  --rcon-password "$(cat rcon-password)"
