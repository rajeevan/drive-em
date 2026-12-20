extends Node
## Play together on the same Wi-Fi (autoload "Net", so it lives on when the map reloads).
## One tablet hosts (an ENet server); the others find it by a little "I'm hosting"
## message broadcast on the Wi-Fi every second, or join by typing the host's code.
## Each tablet sends where its car is 15 times a second; the host owns the stars.

signal changed                              # role / players / found games changed
signal welcome(map: String, seed: int)      # (client) the host's map
signal car_state(id: int, xf: Transform3D, vel: Vector3, speed: float)
signal car_look(id: int, look: Dictionary)
signal honk(id: int, kind: String)
signal stars(list: Array)                   # (client) the host's star spots
signal star_taken(index: int)
signal want_stars(id: int)                  # (host) a friend needs the star spots
signal peer_joined(id: int)
signal peer_left(id: int)
signal ended(why: String)                   # we're no longer playing together

const PORT := 24680
const FIND_PORT := 24681
const MAX_FRIENDS := 3
const TAG := "LDRIVE1"

var role := ""            # "" / "host" / "client" / "joining"
var code := ""            # host's code, e.g. "1-37"
var map_name := ""        # what the host is playing (shown to others)
var found := {}           # ip -> {code, map, players, seen}
var friends: Array = []   # connected peer ids (other than us)
var _beacon: PacketPeerUDP
var _listen: PacketPeerUDP
var _beacon_t := 0.0
var _join_t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)

func active() -> bool:
	return role == "host" or role == "client"

func is_host() -> bool:
	return role == "host"

func is_client() -> bool:
	return role == "client"

func players() -> int:
	return friends.size() + 1 if active() else 1

# ------------------------------------------------------------------ addresses and codes

## This tablet's Wi-Fi address (a private IPv4 one).
static func local_ip() -> String:
	var best := ""
	for a in IP.get_local_addresses():
		if a.contains(":") or a.begins_with("127.") or a.begins_with("169.254."):
			continue
		if a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("172."):
			if best == "" or a.begins_with("192.168."):
				best = a
	return best

## The code friends type: the last two numbers of the address, e.g. "1-37".
static func code_for(ip: String) -> String:
	var p := ip.split(".")
	if p.size() != 4:
		return ""
	return "%s-%s" % [p[2], p[3]]

## Back from a code to an address on our own network.
static func ip_for(c: String, mine: String) -> String:
	var m := mine.split(".")
	if m.size() != 4:
		return ""
	var parts := c.strip_edges().replace(" ", "-").replace(".", "-").split("-", false)
	if parts.size() == 1 and parts[0].is_valid_int():
		return "%s.%s.%s.%s" % [m[0], m[1], m[2], parts[0]]
	if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
		return "%s.%s.%s.%s" % [m[0], m[1], parts[0], parts[1]]
	return ""

# ------------------------------------------------------------------ hosting and joining

func host(map_title: String) -> bool:
	leave(false)
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(PORT, MAX_FRIENDS) != OK:
		return false
	multiplayer.multiplayer_peer = peer
	role = "host"
	map_name = map_title
	code = code_for(local_ip())
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	changed.emit()
	return true

func join(ip: String) -> bool:
	leave(false)
	if ip == "":
		return false
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(ip, PORT) != OK:
		return false
	multiplayer.multiplayer_peer = peer
	role = "joining"
	code = code_for(ip)
	_join_t = 8.0
	changed.emit()
	return true

func join_code(c: String) -> bool:
	return join(ip_for(c, local_ip()))

func leave(tell := true) -> void:
	var was := role
	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	role = ""
	friends.clear()
	_beacon = null
	if tell and was != "":
		ended.emit("left")
	changed.emit()

## Look for games on the Wi-Fi (while the "Play together" screen is open).
func start_finding() -> void:
	if _listen != null:
		return
	_listen = PacketPeerUDP.new()
	if _listen.bind(FIND_PORT) != OK:
		_listen = null

func stop_finding() -> void:
	if _listen != null:
		_listen.close()
	_listen = null
	found.clear()

func _process(dt: float) -> void:
	if role == "host" and _beacon != null:
		_beacon_t -= dt
		if _beacon_t <= 0.0:
			_beacon_t = 1.0
			var msg := JSON.stringify({"t": TAG, "code": code, "map": map_name, "players": players()}).to_utf8_buffer()
			for dest in _broadcast_addresses():
				_beacon.set_dest_address(dest, FIND_PORT)
				_beacon.put_packet(msg)
	if _listen != null:
		while _listen.get_available_packet_count() > 0:
			var pk := _listen.get_packet()
			var ip := _listen.get_packet_ip()
			var d = JSON.parse_string(pk.get_string_from_utf8())
			if d is Dictionary and d.get("t", "") == TAG and ip != local_ip():
				var is_new := not found.has(ip)
				found[ip] = {"code": str(d.get("code", "")), "map": str(d.get("map", "")), "players": int(d.get("players", 1)), "seen": Time.get_ticks_msec()}
				if is_new:
					changed.emit()
		for ip in found.keys():
			if Time.get_ticks_msec() - int(found[ip].seen) > 4000:
				found.erase(ip)
				changed.emit()
	if role == "joining":
		_join_t -= dt
		if _join_t <= 0.0:
			leave(false)
			ended.emit("no_game")

func _broadcast_addresses() -> Array:
	var out := ["255.255.255.255"]
	var p := local_ip().split(".")
	if p.size() == 4:
		out.append("%s.%s.%s.255" % [p[0], p[1], p[2]])
	return out

# ------------------------------------------------------------------ connection events

func _on_peer_connected(id: int) -> void:
	if not friends.has(id):
		friends.append(id)
	peer_joined.emit(id)
	changed.emit()

func _on_peer_disconnected(id: int) -> void:
	friends.erase(id)
	peer_left.emit(id)
	changed.emit()

func _on_connected() -> void:
	role = "client"
	changed.emit()

func _on_failed() -> void:
	leave(false)
	ended.emit("no_game")

func _on_server_gone() -> void:
	var ids := friends.duplicate()
	leave(false)
	for id in ids:
		peer_left.emit(id)
	ended.emit("host_left")

# ------------------------------------------------------------------ messages

func send_car(xf: Transform3D, vel: Vector3, speed: float) -> void:
	if active() and not friends.is_empty():
		_car.rpc(xf, vel, speed)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _car(xf: Transform3D, vel: Vector3, speed: float) -> void:
	car_state.emit(multiplayer.get_remote_sender_id(), xf, vel, speed)

func send_look(look: Dictionary, to := 0) -> void:
	if not active():
		return
	if to != 0:
		_look.rpc_id(to, look)
	else:
		_look.rpc(look)

@rpc("any_peer", "call_remote", "reliable")
func _look(look: Dictionary) -> void:
	car_look.emit(multiplayer.get_remote_sender_id(), look)

func send_honk(kind: String) -> void:
	if active():
		_honk.rpc(kind)

@rpc("any_peer", "call_remote", "reliable")
func _honk(kind: String) -> void:
	honk.emit(multiplayer.get_remote_sender_id(), kind)

## Host -> one friend (to = id) or everyone (to = 0): play this map.
func send_welcome(map: String, seed: int, to := 0) -> void:
	if not is_host():
		return
	if to != 0:
		_welcome.rpc_id(to, map, seed)
	else:
		_welcome.rpc(map, seed)

@rpc("authority", "call_remote", "reliable")
func _welcome(map: String, seed: int) -> void:
	welcome.emit(map, seed)

func send_stars(list: Array, to := 0) -> void:
	if not is_host():
		return
	if to != 0:
		_stars.rpc_id(to, list)
	else:
		_stars.rpc(list)

@rpc("authority", "call_remote", "reliable")
func _stars(list: Array) -> void:
	stars.emit(list)

func ask_stars() -> void:
	if is_client():
		_want_stars.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _want_stars() -> void:
	want_stars.emit(multiplayer.get_remote_sender_id())

func send_star_taken(i: int) -> void:
	if active():
		_star_taken.rpc(i)

@rpc("any_peer", "call_remote", "reliable")
func _star_taken(i: int) -> void:
	star_taken.emit(i)
