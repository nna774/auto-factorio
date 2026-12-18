#!/bin/zsh
# RCON 付きでローカル専用サーバーを起動する。
# 引数なし: 最新のセーブから再開（どれが最新かはゲームが決め、更新時刻どおりとは限らない）。
# <セーブ名>: saves/<セーブ名>.zip から再開。止める時はこのセーブに上書きされる。
# --new: claude-freeplay シナリオで新規開始。
cd "${0:A:h}"
F="$HOME/Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/MacOS/factorio"
if [[ "$1" == "--new" ]]; then
  start=(--start-server-load-scenario claude-freeplay)
elif [[ -n "$1" ]]; then
  [[ -f "write/saves/$1.zip" ]] || { echo "write/saves/$1.zip がない" >&2; exit 1; }
  start=(--start-server "$PWD/write/saves/$1.zip")
else
  start=(--start-server-load-latest)
fi
exec "$F" --config "$PWD/config.ini" "${start[@]}" \
  --server-settings "$PWD/server-settings.json" \
  --bind 127.0.0.1:34197 \
  --rcon-bind 127.0.0.1:27015 \
  --rcon-password "$(cat rcon-password)"
