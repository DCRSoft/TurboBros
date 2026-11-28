extends RefCounted
## Protocolo entre el juego y el servidor de salas (lo usan los dos lados).
## Canal 0: mensajes de control (diccionarios). Canales 1-3: datos del juego, que el servidor solo reenvía con la
## cabecera [modo u8][canal u8][equipo i32] (hacia el servidor el equipo es el destino; desde el servidor, el origen).

const PORT := 24680
const CHANNELS := 4
const CONTROL := 0
const HEADER := 6
const MAX_PACKET := 32768       ## bytes de datos por paquete
const MAX_CONTROL := 4096
const CODE_LENGTH := 5
const CODE_ALPHABET := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"   ## sin letras que se confunden (I, L, O, 0, 1)
const ROOM_SIZE := 12           ## equipos por sala
const TIMEOUT_MIN_MS := 20000   ## sin respuesta este tiempo como mínimo antes de dar por perdida una conexión
const TIMEOUT_MAX_MS := 45000


static func control(msg: Dictionary) -> PackedByteArray:
	return var_to_bytes(msg)


## Mensaje de control recibido, o {} si no es válido (nunca crea objetos).
static func read_control(data: PackedByteArray) -> Dictionary:
	if data.size() < 8 or data.size() > MAX_CONTROL:
		return {}
	var v: Variant = bytes_to_var(data)
	if v is Dictionary and v.get("t") is String:
		return v
	return {}


static func pack(mode: int, channel: int, peer: int, payload: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(HEADER)
	out.encode_u8(0, mode)
	out.encode_u8(1, channel)
	out.encode_s32(2, peer)
	out.append_array(payload)
	return out


## Canal de ENet y opciones de envío según el modo de transferencia (MultiplayerPeer.TransferMode).
static func enet_channel(mode: int) -> int:
	match mode:
		MultiplayerPeer.TRANSFER_MODE_RELIABLE: return 1
		MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED: return 2
	return 3


static func enet_flags(mode: int) -> int:
	match mode:
		MultiplayerPeer.TRANSFER_MODE_RELIABLE: return ENetPacketPeer.FLAG_RELIABLE
		MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED: return ENetPacketPeer.FLAG_UNRELIABLE_FRAGMENT
	return ENetPacketPeer.FLAG_UNSEQUENCED | ENetPacketPeer.FLAG_UNRELIABLE_FRAGMENT


static func clean_code(text: String) -> String:
	var out := ""
	for c in text.to_upper():
		if CODE_ALPHABET.contains(c):
			out += c
	return out.left(CODE_LENGTH)
