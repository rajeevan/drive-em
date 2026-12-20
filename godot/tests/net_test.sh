#!/bin/sh
# Two copies of the game talking over the network on this machine.
cd "$(dirname "$0")/.."
ROLE=host godot --headless --script tests/net_test.gd > /tmp/net_host.log 2>&1 &
H=$!
sleep 3
ROLE=client godot --headless --script tests/net_test.gd > /tmp/net_client.log 2>&1
wait $H
grep -E "^  (ok|FAIL)|FAILURES|^net" /tmp/net_host.log /tmp/net_client.log
