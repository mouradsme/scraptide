extends Node
## Autoload "Net": lobby, connection handling and room codes.
## The host is the authoritative server and also player slot 0.

signal players_changed
signal status(msg: String, is_error: bool)
signal connected_ok
signal session_ended(reason: String)
signal hosts_changed

# LAN discovery: hosts announce themselves, joiners list them (no typing IPs)
const DISC_BEACON := 7788 # joiners listen here for host announcements
const DISC_QUERY := 7789 # hosts listen here for "who's hosting?" questions
const DISC_TAG := "SCRTIDE1"
const JOIN_TIMEOUT := 10.0
var scanning := false # set by the main menu while it shows the join options
var found := {} # "ip:port" -> {ip, port, name, players, max, in_game, style, t}
var _host_udp: PacketPeerUDP
var _scan_udp: PacketPeerUDP
var _disc_t := 0.0
var _join_t := -1.0 # seconds since we started connecting, -1 when not joining
var _join_target := ""
var _verified := {} # host: peers whose game version matched
var _pending := {} # host: peer id -> seconds left to say hello
var protocol := 0 # fingerprint of every network call; must match to play together

const CODE_ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

var players: Dictionary = {} # peer_id (or AI id) -> {name, bot, slot, ai}
var level := 0 # arena, index into ST.maps()
var plan_time := 15 # seconds to plan each turn
var friendly_fire := false # teams: can teammates hurt each other?
var local_name := "Player"
var local_bot := "bulwark"
var autoplay := false # testing: the computer plays for you
var match_seed := 0
var practice := false
var in_game := false
var last_end_reason := ""


func _ready() -> void:
	protocol = _compute_protocol()
	_setup_input()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	var n := OS.get_environment("USERNAME")
	if n == "":
		n = OS.get_environment("USER")
	if n != "":
		local_name = n.substr(0, 12)
	_handle_cmdline.call_deferred()


## Optional launch flags (after "--"), handy for testing two windows quickly:
##   --name=Ana --bot=zip --host | --join=127.0.0.1 | --practice
##   --autostart (host starts as soon as player 2 joins) --shot=file.png:seconds
func _handle_cmdline() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	if args.has("name"):
		local_name = args.name
	if args.has("bot") and ST.BOTS.has(args.bot):
		local_bot = args.bot
	if args.has("shot"):
		for shot in args.shot.split(","):
			var parts: PackedStringArray = shot.split(":")
			_screenshot_later(parts[0], float(parts[1]) if parts.size() > 1 else 3.0)
	if args.has("quit"):
		get_tree().create_timer(float(args.quit)).timeout.connect(get_tree().quit)
	if args.has("bots"):
		# Fill the lobby with AI bots once hosting / practicing (host only)
		(func():
			await get_tree().create_timer(0.3).timeout
			for i in int(args.bots):
				add_ai_bot()
			if args.has("teams"):
				preset_teams(int(args.teams))
			if args.has("ff"):
				friendly_fire = true
			if args.has("practice"):
				start_match()).call()
	if args.has("autostart"):
		# --autostart or --autostart=N: host starts once N players (bots included) are in
		var need := int(args.autostart) if args.autostart != "" else 2
		players_changed.connect(func():
			if can_start() and not in_game and players.size() >= need:
				start_match.call_deferred())
	if args.has("protocol"):
		protocol = int(args.protocol) # testing: pretend to be another build
	if args.has("plantime"):
		plan_time = maxi(1, int(args.plantime))
	if args.has("autoplay"):
		autoplay = true
	if args.has("map"):
		level = clampi(int(args.map), 0, ST.map_count() - 1)
	if args.has("practice"):
		start_practice(not args.has("bots"))
		_menu_call("_set_state", "lobby")
	elif args.has("host"):
		if host_game(int(args.port) if args.has("port") else ST.PORT) == OK:
			_menu_call("_set_state", "lobby")
	elif args.has("join"):
		join_game(args.join if args.join != "" else "127.0.0.1")


func _menu_call(method: String, arg) -> void:
	var s := get_tree().current_scene
	if s and s.has_method(method):
		s.call(method, arg)


func _screenshot_later(path: String, secs: float) -> void:
	await get_tree().create_timer(secs).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("saved screenshot ", path)


func _setup_input() -> void:
	var map := {
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"special": [KEY_SPACE, KEY_SHIFT, KEY_E],
	}
	for action in map:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in map[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("attack", mb)
	var mb2 := InputEventMouseButton.new()
	mb2.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("special", mb2)


# ------------------------------------------------------------------ sessions
func host_game(port: int = ST.PORT) -> Error:
	leave(false)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, ST.MAX_PLAYERS - 1)
	if err != OK:
		status.emit("Could not open port %d (is another host running?)" % port, true)
		return err
	multiplayer.multiplayer_peer = peer
	practice = false
	players = {}
	players[1] = _new_entry(local_name, local_bot, false)
	players_changed.emit()
	status.emit("Hosting. Share the room code, or add bots.", false)
	return OK


func join_game(text: String) -> Error:
	leave(false)
	var target := parse_target(text)
	if target.is_empty():
		status.emit("That room code or IP doesn't look right.", true)
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(target.ip, target.port)
	if err != OK:
		status.emit("Could not start connection.", true)
		return err
	multiplayer.multiplayer_peer = peer
	practice = false
	_join_t = 0.0
	_join_target = "%s:%d" % [target.ip, target.port]
	status.emit("Connecting to %s ..." % _join_target, false)
	return OK


## Offline lobby: you plus AI bots, no network.
func start_practice(start_now: bool = false) -> void:
	leave(false)
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	practice = true
	players = {}
	players[1] = _new_entry(local_name, local_bot, false)
	add_ai_bot()
	if start_now:
		start_match()


func _free_slot() -> int:
	var used := []
	for id in players:
		used.append(players[id].slot)
	for i in ST.MAX_PLAYERS:
		if not i in used:
			return i
	return 0


func _new_entry(pname: String, bot_id: String, ai: bool) -> Dictionary:
	var s := _free_slot()
	var team := s
	if players.size() >= 2 and not is_ffa():
		# a team game is set up: join the smallest team
		var counts := {}
		for p in players.values():
			counts[int(p.team)] = int(counts.get(int(p.team), 0)) + 1
		var best := 99
		for t in counts:
			if counts[t] < best:
				best = counts[t]
				team = t
	return {"name": pname, "bot": bot_id if ST.BOTS.has(bot_id) else "bulwark", "slot": s, "team": team, "ai": ai}


func _broadcast() -> void:
	_sync_lobby.rpc(players, level, {"plan": plan_time, "ff": friendly_fire})


func is_full() -> bool:
	return players.size() >= ST.MAX_PLAYERS


## Host only: add a computer-controlled bot to the lobby.
func add_ai_bot() -> void:
	if not multiplayer.is_server() or is_full() or in_game:
		return
	var id := ST.AI_ID_BASE
	while players.has(id):
		id += 1
	var taken := []
	for k in players:
		taken.append(players[k].name)
	var nm: String = ST.AI_NAMES[randi() % ST.AI_NAMES.size()]
	while nm in taken:
		nm = ST.AI_NAMES[randi() % ST.AI_NAMES.size()] + "-" + str(randi() % 90 + 10)
	players[id] = _new_entry(nm, ST.BOT_IDS[randi() % ST.BOT_IDS.size()], true)
	_broadcast()


## Host only: remove an AI bot or kick a player.
func remove_player(id: int) -> void:
	if not multiplayer.is_server() or id == 1 or not players.has(id):
		return
	if players[id].ai:
		players.erase(id)
		_broadcast()
	elif multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.disconnect_peer(id)


## Host only: cycle an AI bot's chassis.
func cycle_ai_bot(id: int) -> void:
	if multiplayer.is_server() and players.has(id) and players[id].ai:
		players[id].bot = ST.BOT_IDS[(ST.BOT_IDS.find(players[id].bot) + 1) % ST.BOT_IDS.size()]
		_broadcast()


## Host only: pick the arena (step through the list with +1 / -1).
func cycle_level(step: int) -> void:
	if multiplayer.is_server() and not in_game:
		level = posmod(level + step, ST.map_count())
		_broadcast()


## Host only: step the planning time through its presets.
func cycle_plan_time(step: int) -> void:
	if multiplayer.is_server() and not in_game:
		var i := ST.PLAN_TIMES.find(plan_time)
		plan_time = ST.PLAN_TIMES[posmod((i if i >= 0 else 2) + step, ST.PLAN_TIMES.size())]
		_broadcast()


func leave(go_menu: bool = true) -> void:
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	practice = false
	in_game = false
	if go_menu:
		get_tree().change_scene_to_file("res://scenes/menu.tscn")


func is_online() -> bool:
	var p := multiplayer.multiplayer_peer
	return p != null and not (p is OfflineMultiplayerPeer) and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func set_local_bot(bot_id: String) -> void:
	local_bot = bot_id
	if not is_online() and not practice:
		return
	if multiplayer.is_server():
		_set_bot(1, bot_id)
	else:
		_rpc_set_bot.rpc_id(1, bot_id)


func team_count() -> int:
	var teams := {}
	for id in players:
		teams[int(players[id].get("team", players[id].slot))] = true
	return teams.size()


## True when every player is on their own team (a plain free-for-all).
func is_ffa() -> bool:
	return team_count() == players.size()


func can_start() -> bool:
	return multiplayer.is_server() and players.size() >= 2 and team_count() >= 2


func start_reason() -> String:
	if players.size() < 2:
		return "ADD A BOT OR WAIT FOR PLAYERS"
	if team_count() < 2:
		return "EVERYONE IS ON ONE TEAM"
	return "START MATCH"


## Move a player to the next team (A-D). The host can move anyone; players move themselves.
func cycle_team(id: int) -> void:
	if multiplayer.is_server():
		_do_cycle_team(id)
	elif id == multiplayer.get_unique_id():
		_rpc_cycle_team.rpc_id(1)


func _do_cycle_team(id: int) -> void:
	if players.has(id) and not in_game:
		players[id].team = (int(players[id].get("team", 0)) + 1) % ST.MAX_PLAYERS
		_broadcast()


@rpc("any_peer", "reliable")
func _rpc_cycle_team() -> void:
	if multiplayer.is_server():
		_do_cycle_team(multiplayer.get_remote_sender_id())


## Host only: n = 0 for free-for-all, otherwise deal everyone into n teams.
func preset_teams(n: int) -> void:
	if not multiplayer.is_server() or in_game:
		return
	var ids: Array = players.keys()
	ids.sort_custom(func(a, b): return players[a].slot < players[b].slot)
	for i in ids.size():
		players[ids[i]].team = players[ids[i]].slot if n <= 0 else i % n
	_broadcast()


func set_friendly_fire(on: bool) -> void:
	if multiplayer.is_server() and not in_game:
		friendly_fire = on
		_broadcast()


func start_match() -> void:
	if not multiplayer.is_server():
		return
	_begin_game.rpc(randi())


## Host only: everyone goes back to the lobby screen, connections stay open.
func back_to_lobby() -> void:
	if multiplayer.is_server():
		_back_to_lobby.rpc()


# ------------------------------------------------------------------ callbacks
func _on_connected() -> void:
	_join_t = -1.0
	players.clear()
	_aa_hello.rpc_id(1, protocol, local_name, local_bot)
	connected_ok.emit()
	status.emit("Connected! Waiting for the host to start.", false)
	# An older host build never answers the version check
	await get_tree().create_timer(6.0).timeout
	if is_online() and not multiplayer.is_server() and players.is_empty():
		_end_session("The host didn't answer. It probably runs a different version of Scraptide: install the same build on every device.")


## A fingerprint of all network calls (names, argument counts, modes) in the
## scripts that talk over the network. Two builds only play together when it
## matches, so an old APK can't send garbage to a newer host.
static func _compute_protocol() -> int:
	var parts := []
	for path in ["res://scripts/net.gd", "res://scripts/game.gd"]:
		var sc: Script = load(path)
		var cfg: Dictionary = sc.get_rpc_config()
		var argc := {}
		for m in sc.get_script_method_list():
			argc[m.name] = m.args.size()
		var names: Array = cfg.keys()
		names.sort()
		for n in names:
			parts.append("%s:%s:%d:%s" % [path.get_file(), n, argc.get(n, -1), str(cfg[n])])
	return hash("|".join(parts)) & 0x7FFFFFFF

func _on_connection_failed() -> void:
	_fail_join()


func _fail_join() -> void:
	_join_t = -1.0
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	status.emit("Couldn't reach %s. Check that both devices are on the same Wi-Fi or hotspot, the host is still in the lobby, and a PC host lets Scraptide/Godot through Windows Firewall (UDP %d)." % [_join_target, ST.PORT], true)


# ------------------------------------------------------------------ LAN discovery
func _process(delta: float) -> void:
	for id in _pending.keys():
		_pending[id] -= delta
		if _pending[id] <= 0.0:
			# Silent peer: an old build that doesn't know the version check
			_pending.erase(id)
			if multiplayer.multiplayer_peer is ENetMultiplayerPeer and multiplayer.is_server():
				multiplayer.multiplayer_peer.disconnect_peer(id)
	if _join_t >= 0.0:
		_join_t += delta
		if _join_t > JOIN_TIMEOUT:
			_fail_join()
	_disc_t -= delta
	var tick := _disc_t <= 0.0
	if tick:
		_disc_t = 1.0
	_host_discovery(tick)
	_scan_discovery(tick, delta)


func _is_hosting_online() -> bool:
	var p := multiplayer.multiplayer_peer
	return p is ENetMultiplayerPeer and multiplayer.is_server() and not practice


func _beacon() -> PackedByteArray:
	var info := [DISC_TAG, local_name.replace("|", " "), players.size(), ST.MAX_PLAYERS, ST.PORT, 1 if in_game else 0, level, protocol]
	return "|".join(info.map(func(x): return str(x))).to_utf8_buffer()


## Send to the global broadcast and to each local /24 subnet (some phones only pass the latter).
func _broadcast_to(udp: PacketPeerUDP, port: int, data: PackedByteArray) -> void:
	var dests := ["255.255.255.255"]
	for a in lan_ips():
		var p: PackedStringArray = a.split(".")
		dests.append("%s.%s.%s.255" % [p[0], p[1], p[2]])
	for d in dests:
		udp.set_dest_address(d, port)
		udp.put_packet(data)


func _host_discovery(tick: bool) -> void:
	if not _is_hosting_online():
		if _host_udp:
			_host_udp.close()
			_host_udp = null
		return
	if _host_udp == null:
		_host_udp = PacketPeerUDP.new()
		_host_udp.set_broadcast_enabled(true)
		_host_udp.bind(DISC_QUERY)
	if tick and not in_game:
		_broadcast_to(_host_udp, DISC_BEACON, _beacon())
	while _host_udp.get_available_packet_count() > 0:
		var pkt := _host_udp.get_packet().get_string_from_utf8()
		if pkt == DISC_TAG + "?" and not in_game:
			_host_udp.set_dest_address(_host_udp.get_packet_ip(), _host_udp.get_packet_port())
			_host_udp.put_packet(_beacon())


func _scan_discovery(tick: bool, _delta: float) -> void:
	if not scanning:
		if _scan_udp:
			_scan_udp.close()
			_scan_udp = null
		if not found.is_empty():
			found.clear()
			hosts_changed.emit()
		return
	if _scan_udp == null:
		_scan_udp = PacketPeerUDP.new()
		_scan_udp.set_broadcast_enabled(true)
		if _scan_udp.bind(DISC_BEACON) != OK:
			_scan_udp.bind(0) # another copy is listening; we still get answers to our questions
	var changed := false
	if tick:
		_broadcast_to(_scan_udp, DISC_QUERY, (DISC_TAG + "?").to_utf8_buffer())
	while _scan_udp.get_available_packet_count() > 0:
		var parts := _scan_udp.get_packet().get_string_from_utf8().split("|")
		var ip := _scan_udp.get_packet_ip()
		if parts.size() < 7 or parts[0] != DISC_TAG or ip == "":
			continue
		var key := "%s:%s" % [ip, parts[4]]
		if not found.has(key):
			changed = true
		found[key] = {"ip": ip, "port": int(parts[4]), "name": parts[1], "players": int(parts[2]),
			"max": int(parts[3]), "in_game": parts[5] == "1", "map": int(parts[6]),
			"same": parts.size() > 7 and int(parts[7]) == protocol, "t": Time.get_ticks_msec()}
	for k in found.keys():
		if Time.get_ticks_msec() - int(found[k].t) > 4000:
			found.erase(k)
			changed = true
	if changed:
		hosts_changed.emit()


func _on_server_disconnected() -> void:
	_end_session("The host left the game.")


func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		_pending[id] = 4.0 # must say hello with a matching version soon

func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	_pending.erase(id)
	_verified.erase(id)
	var who: String = players.get(id, {}).get("name", "A player")
	players.erase(id)
	_broadcast()
	if in_game:
		var game := get_tree().current_scene
		if game and game.has_method("on_player_left"):
			game.on_player_left(id)
	status.emit("%s left." % who, true)


func _end_session(reason: String) -> void:
	last_end_reason = reason
	var was_in_game := in_game
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	in_game = false
	if was_in_game:
		var game := get_tree().current_scene
		if game and game.has_method("on_opponent_left"):
			game.on_opponent_left()
			session_ended.emit(reason)
			return
	session_ended.emit(reason)
	status.emit(reason, true)
	players_changed.emit()


# ------------------------------------------------------------------ rpcs
# _aa_hello and _ab_rejected keep names that sort first, so they keep the
# same network slot in every future build and the version check always works.
@rpc("any_peer", "reliable")
func _aa_hello(proto: int, pname: String, bot_id: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	_pending.erase(id)
	if proto != protocol:
		_ab_rejected.rpc_id(id, "This match runs a different version of Scraptide. Install the same build on every device.")
		_drop_later(id)
		return
	if in_game:
		_ab_rejected.rpc_id(id, "That match has already started.")
		_drop_later(id)
		return
	if is_full():
		_ab_rejected.rpc_id(id, "That match is full.")
		_drop_later(id)
		return
	_verified[id] = true
	_register(id, pname, bot_id)


@rpc("authority", "reliable")
func _ab_rejected(reason: String) -> void:
	_end_session(reason)


func _drop_later(id: int) -> void:
	await get_tree().create_timer(0.5).timeout
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer and multiplayer.is_server() and id in multiplayer.get_peers():
		multiplayer.multiplayer_peer.disconnect_peer(id)


func _register(id: int, pname: String, bot_id: String) -> void:
	if in_game or is_full():
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	var nm := pname.strip_edges().substr(0, 14)
	if nm == "":
		nm = "Player %d" % (players.size() + 1)
	players[id] = _new_entry(nm, bot_id, false)
	_broadcast()
	status.emit("%s joined!" % nm, false)


@rpc("any_peer", "reliable")
func _rpc_set_bot(bot_id: String) -> void:
	if multiplayer.is_server():
		_set_bot(multiplayer.get_remote_sender_id(), bot_id)


func _set_bot(id: int, bot_id: String) -> void:
	if players.has(id) and ST.BOTS.has(bot_id) and not in_game:
		players[id].bot = bot_id
		_broadcast()


@rpc("authority", "call_local", "reliable")
func _sync_lobby(p: Dictionary, lv: int, opts: Dictionary) -> void:
	players = p
	level = clampi(lv, 0, ST.map_count() - 1)
	plan_time = int(opts.get("plan", 15))
	friendly_fire = bool(opts.get("ff", false))
	players_changed.emit()


@rpc("authority", "call_local", "reliable")
func _back_to_lobby() -> void:
	in_game = false
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


@rpc("authority", "call_local", "reliable")
func _begin_game(seed_v: int) -> void:
	match_seed = seed_v
	in_game = true
	get_tree().change_scene_to_file("res://scenes/game.tscn")


# ------------------------------------------------------------------ room codes
## Room code = the host's IPv4 (and port if not default), packed into base-32.
func make_code(ip: String, port: int = ST.PORT) -> String:
	var parts := ip.split(".")
	if parts.size() != 4:
		return ""
	var v := 0
	for p in parts:
		v = (v << 8) | (int(p) & 255)
	if port != ST.PORT:
		v = (v << 16) | (port & 0xFFFF)
	var s := ""
	var n := 7 if port == ST.PORT else 10
	for i in n:
		s = CODE_ALPHABET[v & 31] + s
		v >>= 5
	return s.substr(0, 4) + "-" + s.substr(4)


func parse_target(text: String) -> Dictionary:
	var t := text.strip_edges()
	if t == "":
		return {}
	if t.contains(".") or t.to_lower() == "localhost":
		var port := ST.PORT
		var host := t
		if t.count(":") == 1:
			host = t.get_slice(":", 0)
			port = int(t.get_slice(":", 1))
		return {"ip": host, "port": port}
	var clean := t.to_upper().replace("-", "").replace(" ", "").replace("O", "0").replace("I", "1").replace("L", "1")
	if clean.length() != 7 and clean.length() != 10:
		return {}
	var v := 0
	for ch in clean:
		var idx := CODE_ALPHABET.find(ch)
		if idx < 0:
			return {}
		v = (v << 5) | idx
	var port := ST.PORT
	if clean.length() == 10:
		port = v & 0xFFFF
		v >>= 16
	var ip := "%d.%d.%d.%d" % [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255]
	return {"ip": ip, "port": port}


## Every private IPv4 address of this device, best first. Phones also carry
## Wi-Fi Direct (p2p, often 192.168.49.1), mobile data (rmnet/ccmni) and VPN
## addresses that the other player can't reach, so those go last.
func lan_ips() -> Array:
	var scored := []
	for itf in IP.get_local_interfaces():
		var n: String = String(itf.get("name", "")).to_lower() + " " + String(itf.get("friendly", "")).to_lower()
		for a in itf.get("addresses", []):
			var ip: String = a
			if not _is_private_v4(ip):
				continue
			var score := 0
			if n.contains("wlan") or n.contains("wi-fi") or n.contains("wifi") or n.contains("ap0") or n.contains("swlan") or n.contains("eth") or n.contains("en0"):
				score += 10
			if n.contains("p2p") or n.contains("rmnet") or n.contains("ccmni") or n.contains("tun") or n.contains("dummy") or n.contains("vethernet") or n.contains("virtual") or n.contains("vmnet") or n.contains("loopback"):
				score -= 20
			if ip.begins_with("192.168.49."):
				score -= 15 # Android Wi-Fi Direct group address
			if ip.begins_with("192.168."):
				score += 2
			scored.append([score, ip])
	if scored.is_empty():
		for a in IP.get_local_addresses():
			if _is_private_v4(a):
				scored.append([0, a])
	scored.sort_custom(func(x, y): return x[0] > y[0])
	var out := []
	for e in scored:
		if not out.has(e[1]):
			out.append(e[1])
	return out


static func _is_private_v4(a: String) -> bool:
	if a.begins_with("192.168.") or a.begins_with("10."):
		return true
	if a.begins_with("172."):
		var b := int(a.split(".")[1])
		return b >= 16 and b < 32
	return false


## Best guess at this machine's LAN address (what the other player connects to).
func lan_ip() -> String:
	var ips := lan_ips()
	return ips[0] if not ips.is_empty() else "127.0.0.1"
