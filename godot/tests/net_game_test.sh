#!/bin/sh
# Two whole games playing together on this machine (needs xvfb-run).
cd "$(dirname "$0")/.."
rm -f /tmp/net_host_stars.txt
ROLE=host xvfb-run -a -s "-screen 0 1280x800x24" godot --rendering-driver opengl3 --script tests/net_game_test.gd > /tmp/ng_host.log 2>&1 &
H=$!
sleep 25
ROLE=client xvfb-run -a -s "-screen 0 1280x800x24" godot --rendering-driver opengl3 --script tests/net_game_test.gd > /tmp/ng_client.log 2>&1
wait $H
grep -E "^  (ok|FAIL)|FAILURES|^game|SCRIPT ERROR" /tmp/ng_host.log /tmp/ng_client.log
