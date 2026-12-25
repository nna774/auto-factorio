#!/bin/zsh
# 録画用の観戦クライアント。ローカルサーバーに "camera" として参加する。
cd "${0:A:h}"
# 書き込み先はこのフォルダーの write/。ワークツリーごとに別の世界を同時に動かせる
mkdir -p write
print -r -- "[path]
read-data=__PATH__system-read-data__
write-data=$PWD/write" > write/config.ini
[[ -f ../server/ports ]] && read rcon game < ../server/ports || game=34197
F="$HOME/Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/MacOS/factorio"
# サーバーが落ちても前のカメラは残り、.lock を握って新しいカメラを起こさせない
pkill -f -- "--config $PWD/(write/)?config.ini" && sleep 2
export SteamAppId=427520 SteamGameId=427520
exec "$F" --config "$PWD/write/config.ini" --mp-connect "127.0.0.1:$game"
