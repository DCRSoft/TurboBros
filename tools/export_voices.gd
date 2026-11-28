extends SceneTree
## Guarda las voces sintetizadas como .wav para escucharlas fuera del juego (o usarlas de guía al grabar).
##   Godot_console.exe --headless --path . --script tools/export_voices.gd -- <carpeta de salida>
## No escribe dentro del proyecto: las grabaciones que sustituyen a la voz sintetizada van en assets/audio/voices/.


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Falta la carpeta de salida")
		quit(1)
		return
	var out := args[0].replace("\\", "/")
	var n := 0
	for c in DataCatalog.characters():
		var dir := "%s/%s" % [out, c.id]
		DirAccess.make_dir_recursive_absolute(dir)
		for kind in VoiceLibrary.KINDS:
			for i in VoiceLibrary.VARIANTS:
				var wav := SfxLibrary._wav(VoiceLibrary.synth(c, kind, i))
				if wav.save_to_wav("%s/%s_%d.wav" % [dir, kind, i + 1]) == OK:
					n += 1
	print("Voces guardadas: ", n, " en ", out)
	quit()
