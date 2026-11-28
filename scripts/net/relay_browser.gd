class_name RelayBrowser
extends RefCounted
## Pide al servidor de salas la lista de partidas visibles. Llamar a poll() en cada fotograma.

signal rooms_received(rooms: Array)
signal failed(reason: String)

const P := preload("res://server/relay_protocol.gd")
const SECONDS := 8.0

var _net: ENetConnection
var _server: ENetPacketPeer
var _started := 0
var _version := ""


func refresh(address: String, port: int, version: String) -> void:
	close()
	_version = version
	_net = ENetConnection.new()
	if _net.create_host(1, P.CHANNELS) == OK:
		_server = _net.connect_to_host(address, port, P.CHANNELS)
	if _server == null:
		close()
		failed.emit("Dirección del servidor no válida")
		return
	_started = Time.get_ticks_msec()


func busy() -> bool:
	return _net != null


func poll() -> void:
	if _net == null:
		return
	if Time.get_ticks_msec() - _started > SECONDS * 1000.0:
		close()
		failed.emit("El servidor de salas no responde")
		return
	while _net != null:
		var ev: Array = _net.service(0)
		match ev[0]:
			ENetConnection.EVENT_CONNECT:
				_server.send(P.CONTROL, P.control({"t": "list", "v": _version}), ENetPacketPeer.FLAG_RELIABLE)
			ENetConnection.EVENT_DISCONNECT:
				close()
				failed.emit("Se perdió la conexión con el servidor de salas")
			ENetConnection.EVENT_RECEIVE:
				var data: PackedByteArray = (ev[1] as ENetPacketPeer).get_packet()
				var msg: Variant = bytes_to_var(data) if data.size() >= 8 else null
				if msg is Dictionary and msg.get("t") == "rooms":
					close()
					rooms_received.emit(msg.get("rooms", []))
			_:
				break


func close() -> void:
	if _net == null:
		return
	if _server != null:
		_server.peer_disconnect_now()
	_net.flush()
	_net.destroy()
	_net = null
	_server = null
