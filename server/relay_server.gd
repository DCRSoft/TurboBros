extends SceneTree
## Arranca el servidor de salas sin ventana. Esta carpeta se puede copiar sola al servidor.
##   godot --headless --script /ruta/a/server/relay_server.gd -- [--port=24680] [--bind=*]

const Core := preload("relay_core.gd")
const P := preload("relay_protocol.gd")
const IDLE_MS := 3        ## pausa entre vueltas (máximo retraso que añade el servidor)

var _core := Core.new()


func _initialize() -> void:
	var port := P.PORT
	var bind := "*"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			port = int(a.get_slice("=", 1))
		elif a.begins_with("--bind="):
			bind = a.get_slice("=", 1)
	_core.verbose = true
	var err := _core.start(port, bind)
	if err != OK:
		push_error("No se pudo abrir el puerto UDP %d (error %d)" % [port, err])
		quit(1)
		return
	print("Servidor de salas de TurboBros escuchando en el puerto UDP %d" % port)


func _process(_delta: float) -> bool:
	_core.poll()
	OS.delay_msec(IDLE_MS)   # la espera de ENet en Godot no bloquea: sin esto el procesador va al tope
	return false


func _finalize() -> void:
	_core.stop()
