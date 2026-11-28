extends SceneTree
## Recorta las 10 tarjetas de pistas de assets/art/tracks_source.webp a assets/art/tracks/<id>.png (título + mapa).
##   Godot_console.exe --headless --path . --script tools/crop_track_art.gd
## Imagen © DCRSoft (derechos reservados, ver LICENSE-ASSETS.md).

const IDS: Array[String] = ["01_costa", "02_neon", "03_bosque", "04_circuito", "05_volcan",
		"06_desierto", "07_industrial", "08_nieve", "09_extremo", "10_fantasia"]
## Rectángulos (x, y, ancho, alto) en la imagen de 1536x1024: solo título y mapa, sin los textos de longitud.
const RECTS: Array[Rect2i] = [
	Rect2i(8, 15, 288, 378), Rect2i(314, 15, 282, 378), Rect2i(607, 15, 290, 378), Rect2i(909, 15, 313, 378), Rect2i(1233, 15, 270, 378),
	Rect2i(8, 488, 302, 326), Rect2i(321, 488, 289, 326), Rect2i(621, 488, 289, 326), Rect2i(922, 488, 298, 326), Rect2i(1230, 488, 300, 326),
]


## [id, rectángulo en tracks_source2.jpg (2528x1696): título y mapa, sin los textos de longitud]
var NEW_CARDS := [["11_cuarzo", Rect2i(4, 26, 486, 622)], ["12_engranajes", Rect2i(508, 26, 470, 622)],
		["13_reactor", Rect2i(994, 26, 486, 622)], ["14_acueducto", Rect2i(1496, 26, 520, 622)],
		["15_alcantarillas", Rect2i(2030, 26, 492, 622)], ["16_bastion", Rect2i(6, 806, 499, 545)],
		["17_laboratorio", Rect2i(524, 806, 478, 545)], ["18_antigravedad", Rect2i(1018, 806, 482, 545)],
		["19_mansion", Rect2i(1515, 806, 497, 545)], ["20_acuatico", Rect2i(2026, 806, 496, 545)]]


var LAST_CARDS := [["21_garganta", Rect2i(4, 26, 486, 622)], ["22_alpino", Rect2i(508, 26, 470, 622)], ["23_catacumbas", Rect2i(994, 26, 486, 622)], ["24_celeste", Rect2i(1496, 26, 520, 622)], ["25_mecanico", Rect2i(2030, 26, 492, 268)], ["26_transcontinental", Rect2i(2030, 436, 492, 218)], ["27_vertical", Rect2i(6, 806, 499, 545)], ["28_archipielago", Rect2i(524, 806, 478, 545)], ["30_sabana", Rect2i(1018, 806, 482, 545)], ["31_megafabrica", Rect2i(1515, 806, 497, 545)], ["32_colapso", Rect2i(2026, 806, 496, 545)]]


func _init() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/art/tracks_source.webp"))
	if img == null:
		push_error("No se pudo abrir tracks_source.webp")
		quit(1)
		return
	print("Imagen: ", img.get_size())
	for i in IDS.size():
		var c := img.get_region(RECTS[i])
		var err := c.save_png(ProjectSettings.globalize_path("res://assets/art/tracks/%s.png" % IDS[i]))
		print(IDS[i], " ", c.get_size(), " ", err)
	# Pistas 11 en adelante: tarjetas de pistas2.jpg (copiada como tracks_source2.jpg)
	var img2 := Image.load_from_file(ProjectSettings.globalize_path("res://assets/art/tracks_source2.jpg"))
	if img2 != null:
		for e in NEW_CARDS:
			var c2 := img2.get_region(e[1])
			c2.resize(c2.get_width() / 2, c2.get_height() / 2, Image.INTERPOLATE_LANCZOS)
			print(e[0], " ", c2.get_size(), " ", c2.save_png(ProjectSettings.globalize_path("res://assets/art/tracks/%s.png" % e[0])))
	var img3 := Image.load_from_file(ProjectSettings.globalize_path("res://assets/art/tracks_source3.jpg"))
	if img3 != null:
		for e in LAST_CARDS:
			var c3 := img3.get_region(e[1])
			c3.resize(c3.get_width() / 2, c3.get_height() / 2, Image.INTERPOLATE_LANCZOS)
			print(e[0], " ", c3.get_size(), " ", c3.save_png(ProjectSettings.globalize_path("res://assets/art/tracks/%s.png" % e[0])))
	quit()
