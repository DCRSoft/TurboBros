extends RefCounted
## Servidor de salas: reparte códigos y reenvía los paquetes entre el creador de la sala (equipo 1) y los demás.
## No simula la carrera ni mira el contenido del juego. No guarda direcciones ni nombres en disco.

const P := preload("relay_protocol.gd")

const MAX_PEERS := 160
const MAX_ROOMS := 40
const MAX_PER_ADDRESS := 24
const IDLE_SECONDS := 20.0        ## sin crear ni entrar a una sala
const BAD_JOINS := 6              ## códigos equivocados antes de cortar (contra el adivinado)
## Límites por segundo [paquetes, bytes]: el creador reenvía el estado de todos a todos.
const LIMIT_MEMBER := [900, 400000]
const LIMIT_HOST := [9000, 2500000]

class Client:
	var peer: ENetPacketPeer
	var address := ""
	var room := ""
	var id := 0
	var since := 0.0
	var window := 0
	var packets := 0
	var bytes := 0
	var bad_joins := 0

class Room:
	var code := ""
	var host: Client
	var members := {}      ## id -> Client (sin el creador)
	var version := ""
	var public := true
	var info := {}

var rooms := {}            ## código -> Room
var verbose := false

var _net := ENetConnection.new()
var _clients := {}         ## ENetPacketPeer -> Client
var _rng := RandomNumberGenerator.new()
var _sweep := 0.0


func start(port: int, bind := "*") -> int:
	_rng.randomize()
	return _net.create_host_bound(bind, port, MAX_PEERS, P.CHANNELS)


func stop() -> void:
	for c: Client in _clients.values():
		c.peer.peer_disconnect_now()
	_clients.clear()
	rooms.clear()
	_net.destroy()


func client_count() -> int:
	return _clients.size()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _log(text: String) -> void:
	if verbose:
		print(Time.get_datetime_string_from_system(), "  ", text)


## Atiende la red; espera como mucho wait_ms si no hay nada.
func poll(wait_ms := 0) -> void:
	var wait := wait_ms
	for _i in 4000:
		var ev: Array = _net.service(wait)
		wait = 0
		var type: int = ev[0]
		if type == ENetConnection.EVENT_NONE or type == ENetConnection.EVENT_ERROR:
			break
		var peer: ENetPacketPeer = ev[1]
		match type:
			ENetConnection.EVENT_CONNECT: _on_connect(peer)
			ENetConnection.EVENT_DISCONNECT: _on_disconnect(peer)
			ENetConnection.EVENT_RECEIVE: _on_packet(peer, peer.get_packet(), ev[3])
	_net.flush()
	var now := _now()
	if now - _sweep > 1.0:
		_sweep = now
		for c: Client in _clients.values():
			if c.room == "" and now - c.since > IDLE_SECONDS:
				c.peer.peer_disconnect_later()


func _on_connect(peer: ENetPacketPeer) -> void:
	var c := Client.new()
	c.peer = peer
	c.address = peer.get_remote_address()
	c.since = _now()
	var same := 0
	for other: Client in _clients.values():
		same += 1 if other.address == c.address else 0
	if same >= MAX_PER_ADDRESS:
		peer.peer_disconnect_now()
		return
	# margen amplio: al cargar una pista una PC lenta deja de contestar varios segundos
	peer.set_timeout(32, P.TIMEOUT_MIN_MS, P.TIMEOUT_MAX_MS)
	_clients[peer] = c


func _on_disconnect(peer: ENetPacketPeer) -> void:
	var c: Client = _clients.get(peer)
	if c == null:
		return
	_clients.erase(peer)
	_leave_room(c)


func _leave_room(c: Client) -> void:
	var room: Room = rooms.get(c.room)
	c.room = ""
	if room == null:
		return
	if room.host == c:
		rooms.erase(room.code)
		_log("sala %s cerrada" % room.code)
		for m: Client in room.members.values():
			m.room = ""
			_send(m, {"t": "closed"})
			m.peer.peer_disconnect_later()
	elif room.members.erase(c.id):
		_send(room.host, {"t": "left", "id": c.id})


func _send(c: Client, msg: Dictionary) -> void:
	c.peer.send(P.CONTROL, P.control(msg), ENetPacketPeer.FLAG_RELIABLE)


func _drop(c: Client, why: String) -> void:
	_log("equipo desconectado: " + why)
	_clients.erase(c.peer)
	_leave_room(c)
	c.peer.peer_disconnect_now()


func _on_packet(peer: ENetPacketPeer, data: PackedByteArray, channel: int) -> void:
	var c: Client = _clients.get(peer)
	if c == null:
		return
	var second := int(_now())
	if second != c.window:
		c.window = second
		c.packets = 0
		c.bytes = 0
	c.packets += 1
	c.bytes += data.size()
	var room: Room = rooms.get(c.room)
	var limit: Array = LIMIT_HOST if room != null and room.host == c else LIMIT_MEMBER
	if c.packets > limit[0] or c.bytes > limit[1]:
		_drop(c, "demasiado tráfico")
		return
	if channel == P.CONTROL:
		var msg := P.read_control(data)
		if msg.is_empty():
			_drop(c, "mensaje no válido")
		else:
			_on_control(c, msg)
	elif room != null:
		_forward(c, room, data)


func _forward(c: Client, room: Room, data: PackedByteArray) -> void:
	if data.size() <= P.HEADER or data.size() > P.MAX_PACKET + P.HEADER:
		return
	var mode := data.decode_u8(0)
	var target := data.decode_s32(2)
	var out := data.duplicate()
	out.encode_s32(2, c.id)
	var ch := P.enet_channel(mode)
	var flags := P.enet_flags(mode)
	if room.host != c:   # un invitado solo habla con el creador de la sala
		room.host.peer.send(ch, out, flags)
		return
	if target > 0:
		var m: Client = room.members.get(target)
		if m != null:
			m.peer.send(ch, out, flags)
		return
	for id: int in room.members:   # 0 = todos; negativo = todos menos ese
		if id != -target:
			(room.members[id] as Client).peer.send(ch, out, flags)


func _on_control(c: Client, msg: Dictionary) -> void:
	var t: String = msg["t"]
	var version := str(msg.get("v", "")).left(40)
	match t:
		"list":
			var out: Array = []
			for room: Room in rooms.values():
				if room.public:
					out.append({"code": room.code, "info": room.info, "players": room.members.size() + 1,
							"compatible": room.version == version})
			_send(c, {"t": "rooms", "rooms": out.slice(0, 20)})
			c.since = _now()
		"create":
			if c.room != "":
				return
			if rooms.size() >= MAX_ROOMS:
				_send(c, {"t": "error", "reason": "El servidor está lleno: inténtalo más tarde"})
				return
			var room := Room.new()
			room.code = _new_code()
			room.host = c
			room.version = version
			room.public = bool(msg.get("public", true))
			room.info = _clean_info(msg.get("info", {}))
			rooms[room.code] = room
			c.room = room.code
			c.id = 1
			_log("sala %s creada" % room.code)
			_send(c, {"t": "created", "code": room.code})
		"join":
			if c.room != "":
				return
			var room: Room = rooms.get(P.clean_code(str(msg.get("code", ""))))
			var reason := ""
			if room == null:
				reason = "No hay ninguna sala con ese código"
				c.bad_joins += 1
			elif room.version != version:
				reason = "Esa sala usa otra versión del juego"
			elif room.members.size() + 1 >= P.ROOM_SIZE:
				reason = "La sala está llena"
			elif str(room.info.get("phase", "")) == "race":
				reason = "Esa sala está en plena carrera"
			if reason != "":
				_send(c, {"t": "error", "reason": reason})
				if c.bad_joins >= BAD_JOINS:
					c.peer.peer_disconnect_later()
				return
			var id := 0
			while id < 2 or room.members.has(id):
				id = _rng.randi_range(2, 0x7ffffffe)
			c.id = id
			c.room = room.code
			room.members[id] = c
			_send(c, {"t": "joined", "id": id, "code": room.code})
			_send(room.host, {"t": "peer", "id": id})
		"info":
			var room: Room = rooms.get(c.room)
			if room != null and room.host == c:
				room.info = _clean_info(msg.get("info", {}))
		"kick":
			var room: Room = rooms.get(c.room)
			if room != null and room.host == c:
				var m: Client = room.members.get(int(msg.get("id", 0)))
				if m != null:
					room.members.erase(m.id)
					m.room = ""
					m.peer.peer_disconnect_later()
					_send(c, {"t": "left", "id": m.id})


func _new_code() -> String:
	while true:
		var code := ""
		for i in P.CODE_LENGTH:
			code += P.CODE_ALPHABET[_rng.randi() % P.CODE_ALPHABET.length()]
		if not rooms.has(code):
			return code
	return ""


## Datos que se muestran en la lista de partidas, acotados.
func _clean_info(raw: Variant) -> Dictionary:
	var d: Dictionary = raw if raw is Dictionary else {}
	return {"name": str(d.get("name", "Jugador")).strip_edges().left(24), "mode": clampi(int(d.get("mode", 0)), 0, 9),
			"bots": clampi(int(d.get("bots", 0)), 0, 11), "phase": str(d.get("phase", "wait")).left(8),
			"track": str(d.get("track", "")).left(40)}
