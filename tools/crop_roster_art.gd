extends SceneTree
## Recorta las tarjetas de personajes y vehículos de assets/art/roster_source.png a assets/art/characters|vehicles/<id>.png.
##   Godot_console.exe --headless --path . --script tools/crop_roster_art.gd
## Imagen © DCRSoft (derechos reservados, ver LICENSE-ASSETS.md).

## Segunda tanda: assets/art/roster_source2.jpg (no se sube al repositorio); las tarjetas se reducen a CARD2_W de ancho.
const CARD2_W := 292
const CARDS2 := {
	"characters/illidan": Rect2i(60, 528, 584, 746), "characters/hit0m1": Rect2i(664, 518, 584, 756),
	"characters/chanekill": Rect2i(1274, 507, 584, 767), "characters/elcris": Rect2i(1873, 521, 588, 753),
}
## Tercera tanda (una tarjeta por imagen, tampoco se suben): roster_source3.jpg y roster_source4.jpg (rótulo ya reescrito).
const CARDS3 := {
	"characters/elpetr": ["roster_source3.jpg", Rect2i(855, 282, 812, 1158)],
	"characters/bolizaur": ["roster_source4.jpg", Rect2i(843, 282, 830, 1158)],
}
const CARDS := {
	"characters/drancr": Rect2i(10, 118, 252, 218), "characters/clarstar": Rect2i(258, 118, 258, 218),
	"characters/ferchaos": Rect2i(524, 118, 240, 218), "characters/end": Rect2i(768, 118, 244, 218),
	"characters/agnelopolus": Rect2i(1014, 118, 250, 218), "characters/polewar": Rect2i(1264, 118, 260, 218),
	"characters/brasa": Rect2i(8, 342, 260, 214), "characters/fungo": Rect2i(256, 342, 262, 214),
	"characters/gloop": Rect2i(524, 342, 234, 214), "characters/grunk": Rect2i(762, 342, 262, 214),
	"characters/huesos": Rect2i(1028, 342, 254, 214), "characters/kraki": Rect2i(1284, 342, 246, 214),
	"characters/ojon": Rect2i(46, 560, 346, 202), "characters/tornillo": Rect2i(408, 560, 346, 202),
	"characters/xyla": Rect2i(756, 560, 350, 202), "characters/zorp": Rect2i(1108, 560, 384, 202),
	"vehicles/azulon": Rect2i(10, 792, 250, 222), "vehicles/chatarrero": Rect2i(262, 792, 258, 222),
	"vehicles/cohete": Rect2i(524, 792, 236, 222), "vehicles/escorpion": Rect2i(762, 792, 250, 222),
	"vehicles/relampago": Rect2i(1014, 792, 250, 222), "vehicles/tanque": Rect2i(1264, 792, 260, 222),
}


func _init() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/art/roster_source.png"))
	if img == null:
		push_error("No se pudo abrir roster_source.png")
		quit(1)
		return
	print("Imagen: ", img.get_size())
	for k in CARDS:
		var c := img.get_region(CARDS[k])
		c.save_png(ProjectSettings.globalize_path("res://assets/art/%s.png" % k))
	var img2 := Image.load_from_file(ProjectSettings.globalize_path("res://assets/art/roster_source2.jpg"))
	if img2 != null:
		for k in CARDS2:
			var c := img2.get_region(CARDS2[k])
			c.resize(CARD2_W, c.get_height() * CARD2_W / c.get_width(), Image.INTERPOLATE_LANCZOS)
			c.save_png(ProjectSettings.globalize_path("res://assets/art/%s.png" % k))
	var extra := 0
	for k in CARDS3:
		var path := ProjectSettings.globalize_path("res://assets/art/" + String(CARDS3[k][0]))
		if not FileAccess.file_exists(path):
			continue
		var c := Image.load_from_file(path).get_region(CARDS3[k][1])
		c.resize(CARD2_W, c.get_height() * CARD2_W / c.get_width(), Image.INTERPOLATE_LANCZOS)
		c.save_png(ProjectSettings.globalize_path("res://assets/art/%s.png" % k))
		extra += 1
	print("Recortes: ", CARDS.size() + (CARDS2.size() if img2 != null else 0) + extra)
	quit()
