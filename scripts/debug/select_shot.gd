extends Node
## Captura de la pantalla de selección (docs/art/seleccion.png). Necesita render.
##   Godot_console.exe --path . res://scenes/debug/select_shot.tscn [-- --tracks]


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	GameSession.reset()
	var a: Array[Seat] = [_seat(Seat.Role.SOLO, 0)]
	var b: Array[Seat] = [_seat(Seat.Role.DRIVER, 1), _seat(Seat.Role.GUNNER, 2)]
	var c: Array[Seat] = [_seat(Seat.Role.SOLO, 3)]
	GameSession.setups = [{"slot": 0, "seats": a, "team": -1}, {"slot": 1, "seats": b, "team": 1}, {"slot": 2, "seats": c, "team": -1}]
	if OS.get_cmdline_user_args().has("--lobby"):   # lobby con 3 jugadores (2 karts) y un equipo
		GameSession.memory = {}
		var lob: Node = load("res://scenes/menu/lobby.tscn").instantiate()
		add_child(lob)
		lob.model.add(Seat.DeviceKind.JOYPAD, 0)
		lob.model.add(Seat.DeviceKind.KEYBOARD, 0)
		lob.model.add(Seat.DeviceKind.KEYBOARD, 1)
		lob.model.cycle_team(0, 1)
		lob.model.cycle_team(1, 1)
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://docs/art/lobby.png"))
		print("Guardado: lobby.png")
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--menu"):
		var mm: Node = load("res://scenes/menu/main_menu.tscn").instantiate()
		add_child(mm)
		await get_tree().create_timer(2.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://docs/art/menu_principal.png"))
		print("Guardado: menu_principal.png")
		get_tree().quit()
		return
	var tracks_screen := OS.get_cmdline_user_args().has("--tracks")
	if OS.get_cmdline_user_args().has("--online"):   # sala en línea: anfitrión local con dos jugadores en esta PC
		NetSession.host_game(7799)
		await get_tree().process_frame
		var scene_o: Node = load("res://scenes/menu/online_lobby.tscn").instantiate()
		add_child(scene_o)
		await get_tree().create_timer(2.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://docs/art/sala_en_linea.png"))
		print("Guardado: sala_en_linea.png")
		NetSession.leave()
		get_tree().quit()
		return
	var scene: Node = load("res://scenes/menu/%s.tscn" % ("track_select" if tracks_screen else "select")).instantiate()
	add_child(scene)
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://docs/art/%s.png" % ("seleccion_pistas" if tracks_screen else "seleccion")))
	print("Guardado: seleccion.png ", img.get_size())
	get_tree().quit()


func _seat(role: Seat.Role, dev: int) -> Seat:
	var s := Seat.new()
	s.role = role
	s.set_joypad(dev)
	return s
