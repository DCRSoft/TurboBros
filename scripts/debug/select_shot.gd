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
		var phase := "wait"
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--phase="):
				phase = arg.get_slice("=", 1)
		await get_tree().process_frame
		if phase != "wait":
			NetSession.set_host_phase("select")
			scene_o.handle_action(0, 0, "swap")
		if phase == "track":
			NetSession.set_host_phase("track")
		await get_tree().create_timer(2.0).timeout
		await RenderingServer.frame_post_draw
		var file := "sala_en_linea%s.png" % ("" if phase == "wait" else "_" + phase)
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://docs/art/" + file))
		print("Guardado: ", file)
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
