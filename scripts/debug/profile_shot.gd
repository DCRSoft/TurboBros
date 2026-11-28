extends Node
## Captura del lobby con perfiles y del diálogo de perfil (docs/art/perfil_*.png). Necesita render.

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	PlayerProfiles.use_path("user://shot_profiles.json")
	PlayerProfiles.use_path("user://shot_profiles.json")
	var a := PlayerProfiles.create("Chilpo")
	var b := PlayerProfiles.create("Dran")
	PlayerProfiles.record_race(a, "03_bosque", 1, 15, 90.0)
	PlayerProfiles.assign(Seat.DeviceKind.KEYBOARD, 0, a)
	PlayerProfiles.assign(Seat.DeviceKind.KEYBOARD, 1, b)
	GameSession.memory.clear()
	var lobby: Control = load("res://scenes/menu/lobby.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	lobby.model.add(Seat.DeviceKind.KEYBOARD, 0)
	lobby.model.add(Seat.DeviceKind.KEYBOARD, 1)
	await get_tree().create_timer(0.5).timeout
	_save("perfil_lobby")
	lobby._open_profile(lobby.model.players[0])
	await get_tree().create_timer(0.4).timeout
	_save("perfil_lista")
	lobby._dialog.handle("down")
	lobby._dialog.handle("down")
	lobby._dialog.handle("down")
	print("ENTRIES ", lobby._dialog._entries)
	lobby._dialog.handle("confirm")
	lobby._dialog.text = "FERCHAOS"
	lobby._dialog._refresh()
	await get_tree().create_timer(0.4).timeout
	_save("perfil_editar")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://shot_profiles.json"))
	get_tree().quit()


func _save(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://docs/art/%s.png" % name))
	print("Guardado ", name)
