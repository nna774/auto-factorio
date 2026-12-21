#!/bin/zsh
# 録画用の観戦クライアント。ローカルサーバーに "camera" として参加する。
cd "${0:A:h}"
F="$HOME/Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/MacOS/factorio"
# サーバーが落ちても前のカメラは残り、.lock を握って新しいカメラを起こさせない
pkill -f -- "--config $PWD/config.ini" && sleep 2
export SteamAppId=427520 SteamGameId=427520
exec "$F" --config "$PWD/config.ini" --mp-connect 127.0.0.1:34197
