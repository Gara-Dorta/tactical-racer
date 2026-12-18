#!/usr/bin/env bash
# Online play tests: the relay's own tests, the in-memory host and client test, then a whole
# race and the online menus through a relay started here on a free port. Needs python3 with websockets.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT=${GODOT:-$(command -v godot || echo "flatpak run org.godotengine.Godot")}

python3 -m unittest server/relay/test_relay.py
$GODOT --headless --path . --script res://tests/online_test.gd

PORT=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
python3 server/relay/relay.py --host 127.0.0.1 --port "$PORT" &
RELAY=$!
trap 'kill $RELAY 2>/dev/null' EXIT
sleep 1
$GODOT --headless --path . --script res://tests/relay_test.gd -- "127.0.0.1:$PORT"
$GODOT --headless --path . --script res://tests/online_play_test.gd -- "127.0.0.1:$PORT"
