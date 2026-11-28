class_name RelayPeer
extends MultiplayerPeerExtension
## Conexión a través del servidor de salas con la misma interfaz que ENetMultiplayerPeer: quien crea la sala es el
## equipo 1 (el "servidor" del juego) y los demás hablan con él. Así el resto del juego no cambia.

signal room_ready(code: String)      ## la sala se creó o se entró en ella
signal relay_lost(reason: String)    ## se perdió el servidor o rechazó la petición

const P := preload("res://server/relay_protocol.gd")
const CONNECT_SECONDS := 8.0

var code := ""

var _net: ENetConnection
var _server: ENetPacketPeer
var _request := {}
var _status := MultiplayerPeer.CONNECTION_DISCONNECTED
var _id := 0
var _hosting := false
var _queue: Array[Dictionary] = []
var _target := 0
var _channel := 0
var _mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE
var _refuse := false
var _members := {}
var _started := 0


## request: {"t": "create"|"join", "v": versión, ...}
func open(address: String, port: int, request: Dictionary) -> int:
	_request = request
	_hosting = request.get("t") == "create"
	_id = 1 if _hosting else 0
	_net = ENetConnection.new()
	var err := _net.create_host(1, P.CHANNELS)
	if err != OK:
		return err
	_server = _net.connect_to_host(address, port, P.CHANNELS)
	if _server == null:
		_net.destroy()
		_net = null
		return ERR_CANT_CONNECT
	_server.set_timeout(32, P.TIMEOUT_MIN_MS, P.TIMEOUT_MAX_MS)
	_status = MultiplayerPeer.CONNECTION_CONNECTING
	_started = Time.get_ticks_msec()
	return OK


## El creador actualiza lo que se ve de su sala en la lista de partidas.
func send_info(info: Dictionary) -> void:
	if _hosting and _status == MultiplayerPeer.CONNECTION_CONNECTED:
		_control({"t": "info", "info": info})


func _control(msg: Dictionary) -> void:
	_server.send(P.CONTROL, P.control(msg), ENetPacketPeer.FLAG_RELIABLE)


func _fail(reason: String) -> void:
	if _status == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	_shutdown()
	relay_lost.emit(reason)


func _shutdown() -> void:
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	_queue.clear()
	_members.clear()
	if _net != null:
		if _server != null:
			_server.peer_disconnect_now()
		_net.flush()
		_net.destroy()
		_net = null
		_server = null


func _poll() -> void:
	if _net == null:
		return
	if _status == MultiplayerPeer.CONNECTION_CONNECTING and Time.get_ticks_msec() - _started > CONNECT_SECONDS * 1000.0:
		_fail("El servidor de salas no responde")
		return
	while _net != null:
		var ev: Array = _net.service(0)
		match ev[0]:
			ENetConnection.EVENT_CONNECT:
				_control(_request)
			ENetConnection.EVENT_DISCONNECT:
				_fail("Se perdió la conexión con el servidor de salas")
			ENetConnection.EVENT_RECEIVE:
				var data: PackedByteArray = (ev[1] as ENetPacketPeer).get_packet()
				if int(ev[3]) == P.CONTROL:
					_on_control(P.read_control(data))
				elif data.size() > P.HEADER:
					_queue.append({"mode": data.decode_u8(0), "channel": data.decode_u8(1), "peer": data.decode_s32(2),
							"data": data.slice(P.HEADER)})
			_:
				break


func _on_control(msg: Dictionary) -> void:
	match msg.get("t", ""):
		"created":
			code = str(msg["code"])
			_status = MultiplayerPeer.CONNECTION_CONNECTED
			room_ready.emit(code)
		"joined":
			code = str(msg["code"])
			_id = int(msg["id"])
			_status = MultiplayerPeer.CONNECTION_CONNECTED
			room_ready.emit(code)
			peer_connected.emit(1)
		"peer":
			var id := int(msg["id"])
			if _refuse:
				_control({"t": "kick", "id": id})
				return
			_members[id] = true
			peer_connected.emit(id)
		"left":
			var id := int(msg["id"])
			if _members.erase(id):
				peer_disconnected.emit(id)
		"closed":
			_fail("El anfitrión cerró la sala")
		"error":
			_fail(str(msg.get("reason", "El servidor rechazó la petición")))


# --- Interfaz de MultiplayerPeer ----------------------------------------------------------

func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _status != MultiplayerPeer.CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	if buffer.size() > P.MAX_PACKET:
		return ERR_OUT_OF_MEMORY
	_server.send(P.enet_channel(_mode), P.pack(_mode, _channel, _target, buffer), P.enet_flags(_mode))
	return OK


func _get_packet_script() -> PackedByteArray:
	return (_queue.pop_front() as Dictionary)["data"] if not _queue.is_empty() else PackedByteArray()


func _get_available_packet_count() -> int:
	return _queue.size()


func _get_packet_peer() -> int:
	return _queue[0]["peer"] if not _queue.is_empty() else 0


func _get_packet_channel() -> int:
	return _queue[0]["channel"] if not _queue.is_empty() else 0


func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return _queue[0]["mode"] if not _queue.is_empty() else MultiplayerPeer.TRANSFER_MODE_RELIABLE


func _get_max_packet_size() -> int:
	return P.MAX_PACKET


func _set_target_peer(peer: int) -> void:
	_target = peer


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _set_transfer_mode(mode: MultiplayerPeer.TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return _mode


func _get_unique_id() -> int:
	return _id


func _is_server() -> bool:
	return _hosting


func _is_server_relay_supported() -> bool:
	return true


func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return _status


func _set_refuse_new_connections(refuse: bool) -> void:
	_refuse = refuse


func _is_refusing_new_connections() -> bool:
	return _refuse


func _disconnect_peer(peer: int, force: bool) -> void:
	if not _hosting:
		_shutdown()
		return
	if _status == MultiplayerPeer.CONNECTION_CONNECTED:
		_control({"t": "kick", "id": peer})
	if _members.erase(peer) and not force:
		peer_disconnected.emit(peer)


func _close() -> void:
	if _net != null:
		_net.flush()
	_shutdown()
