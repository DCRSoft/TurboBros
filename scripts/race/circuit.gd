class_name Circuit
extends Node3D
## Circuito cerrado generado por código desde una curva (Catmull-Rom). La MISMA curva sirve para
## dibujar la carretera, medir el progreso/vueltas y guiar a los bots.
## Muestras a intervalos regulares (step); índice 0 = línea de meta; la carrera avanza hacia índices crecientes.

## Pista (TrackData) y tema (ThemeData); asignar ANTES de añadir el nodo al árbol. Sin asignar: primera pista.
var track: TrackData
var theme: ThemeData

var road_half_width := 8.0
@export var wall_height := 2.5
@export var target_spacing := 3.0

var points := PackedVector3Array()
var tangents := PackedVector3Array()
var rights := PackedVector3Array()
var turn := PackedFloat32Array()   ## giro (rad) entre muestras; positivo = izquierda
var count := 0
var step := 3.0
var length := 0.0
var min_y := 0.0
var open := false          ## recorrido de A a B
var finish_i := 0          ## muestra de la meta (recorrido abierto)
const RUNOFF := 40         ## muestras de carretera después de la meta
const LEADIN := 28         ## muestras de carretera antes de la salida (parrilla)
const BRIDGE_LIP := 0.86   ## fracción de un puente alterno donde está el borde de salto
const BRIDGE_HALF := 4.5   ## media anchura de un puente alterno (la mitad que la carretera: se elige carril al entrar)
const MOUTH_SINK := 0.015  ## en las bocas, el atajo queda este poco por debajo de la carretera (sin escalón)
var pads: Array[Dictionary] = []      ## zonas de turbo: {"pos": Vector3, "radius": float, "i": int}
var ramps: Array[Dictionary] = []     ## rampas: {"i": int, "len": float, "lat": float}
var bridges: Array[Dictionary] = []   ## puentes: {"i0": int, "i1": int, "hazard": String}
var tunnels: Array[Dictionary] = []   ## túneles: {"i0": int, "i1": int}
var obstacle_defs: Array[Dictionary] = []   ## obstáculos (TrackHazards): {"kind", "f", "lat", "amp", "period", "phase"}
var zone_defs: Array[Dictionary] = []       ## zonas especiales: {"kind", "i0", "i1", "push"}
var rain_defs: Array[Dictionary] = []       ## lluvia de meteoritos (TrackAttacks): {"f", "len", "every"}
var merc_defs: Array[Dictionary] = []       ## mercenarios (TrackAttacks): {"f", "lat", "period", "phase"}
var portal_defs: Array[Dictionary] = []     ## portales: {"f": entrada, "to": salida, "lat"}

## Atajo (ruta alterna): sale de la carretera principal en la muestra ia y vuelve a ella en ib.
class Alt:
	var ia := 0
	var ib := 0
	var side := 1.0                       ## lado de la carretera por el que sale (+1 derecha, -1 izquierda)
	var height := 0.0                     ## > 0: puente elevado que acaba en rampa; hay que saltar para volver a la carretera
	var points := PackedVector3Array()
	var tangents := PackedVector3Array()
	var rights := PackedVector3Array()
	var turn := PackedFloat32Array()
	var s_map := PackedFloat32Array()     ## s de la carretera principal que equivale a cada muestra (el progreso cuenta igual)
	var count := 0
	var length := 0.0
	var s_scale := 1.0                    ## metros de carretera principal por metro de atajo
	var half := 8.0                       ## media anchura


var alts: Array[Alt] = []

var _road_colors: Array[Color] = []
var _curb_colors: Array[Color] = []
var _wall_color := Color.WHITE


func _ready() -> void:
	if track == null:
		track = DataCatalog.track(&"")
	if theme == null:
		theme = DataCatalog.theme(track.theme)
	road_half_width = track.road_half_width
	_road_colors = [theme.road_a, theme.road_b]
	_curb_colors = [theme.curb_a, theme.curb_b]
	_wall_color = theme.wall
	_generate_path()
	open = track.open
	finish_i = clampi(int(track.finish_f * count), 10, count - 1) if open else count - 1
	_generate_alts()
	CircuitFeatures.collect(self)
	_build_geometry()
	CircuitFeatures.build(self)


# --- API -------------------------------------------------------------------

## ¿La muestra i tiene carretera? (en los recorridos abiertos solo de la parrilla hasta poco después de la meta)
func in_course(i: int) -> bool:
	return not open or i <= finish_i + RUNOFF or i >= count - LEADIN


## Distancia de carrera por vuelta: la curva entera, o de A a B.
func course_length() -> float:
	return finish_i * step if open else length


## Peligro bajo el puente en la muestra i ("water", "lava", "void") o "" si la carretera no está en un puente.
func bridge_hazard_at(i: int) -> String:
	for b in bridges:
		if i >= int(b["i0"]) and i <= int(b["i1"]):
			return String(b["hazard"])
	return ""


## Progreso de un kart: {"idx": muestra principal equivalente, "s": distancia a lo largo de la carretera principal,
## "tangent": sentido de la marcha en ese punto}. Si el kart va por un atajo, su progreso se mide en el atajo y se traduce a
## la carretera principal (sale en ia y vuelve en ib), así que cuenta igual que ir por la carretera.
func progress_at(pos: Vector3, hint: int, global_search := false, back := 6, fwd := 24) -> Dictionary:
	var idx := nearest_global(pos) if global_search else nearest_index(pos, hint, back, fwd)
	var best_d := _near_dist2(pos, points[idx])
	var res := {"idx": idx, "s": raw_s(pos, idx), "tangent": tangents[idx]}
	for a in alts:
		var bk := -1
		var bd := best_d - 0.01   # a igualdad (zona de unión) se queda la carretera principal
		for k in a.count:
			var d := _near_dist2(pos, a.points[k])
			if d < bd:
				bd = d
				bk = k
		if bk >= 0:
			best_d = bd
			var t := a.tangents[bk]
			var flat := Vector2(t.x, t.z)
			var proj := ((pos.x - a.points[bk].x) * t.x + (pos.z - a.points[bk].z) * t.z) / maxf(flat.length(), 0.001)
			var s_alt := clampf(a.s_map[bk] + proj * a.s_scale, a.ia * step, a.ib * step)
			res = {"idx": posmod(int(s_alt / step), count), "s": s_alt, "tangent": t}
	return res


func wrap_index(i: int) -> int:
	return posmod(i, count)


## Muestra más cercana (distancia horizontal) buscando cerca de "hint" (evita saltos de un tramo a otro).
func nearest_index(pos: Vector3, hint: int, back := 6, fwd := 24) -> int:
	var best := hint
	var best_d := INF
	for o in range(-back, fwd + 1):
		var i := posmod(hint + o, count)
		var d := _near_dist2(pos, points[i])
		if d < best_d:
			best_d = d
			best = i
	return best


func nearest_global(pos: Vector3) -> int:
	var best := 0
	var best_d := INF
	for i in count:
		if not in_course(i):
			continue   # el regreso de un recorrido abierto no existe
		var d := _near_dist2(pos, points[i])
		if d < best_d:
			best_d = d
			best = i
	return best


## Distancia a lo largo del circuito (sin vueltas) de la proyección de pos sobre la muestra idx.
func raw_s(pos: Vector3, idx: int) -> float:
	var t := tangents[idx]
	var rel := pos - points[idx]
	var flat_len := Vector2(t.x, t.z).length()
	var proj := (rel.x * t.x + rel.z * t.z) / maxf(flat_len, 0.001)
	return idx * step + proj


func point_at(s: float) -> Vector3:
	var f := fposmod(s, length) / step
	var i := int(floor(f)) % count
	return points[i].lerp(points[(i + 1) % count], f - floor(f))


func tangent_at(s: float) -> Vector3:
	var f := fposmod(s, length) / step
	var i := int(floor(f)) % count
	return tangents[i].lerp(tangents[(i + 1) % count], f - floor(f)).normalized()


func right_at(s: float) -> Vector3:
	var f := fposmod(s, length) / step
	var i := int(floor(f)) % count
	return rights[i].lerp(rights[(i + 1) % count], f - floor(f)).normalized()


## Parrilla de salida: 2 columnas, filas cada 6 m detrás de la meta.
func grid_transform(slot: int) -> Transform3D:
	var row := slot / 2
	var col := slot % 2
	var s := -(5.0 + row * 6.0)
	var pos := point_at(s) + right_at(s) * (-1.0 if col == 0 else 1.0) * road_half_width * 0.35 + Vector3.UP * 0.7
	return Transform3D(_facing(tangent_at(s)), pos)


func respawn_transform(idx: int) -> Transform3D:
	return Transform3D(_facing(tangents[idx]), points[idx] + Vector3.UP * 1.0)


func item_box_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var rows := maxi(6, int(course_length() / 420.0))   # las pistas muy largas tienen más filas de cajas
	for r in rows:
		var s := (r + 0.5) * (course_length() - 40.0 if open else length) / rows + 20.0
		for lat in [-0.45, 0.0, 0.45]:
			out.append(point_at(s) + right_at(s) * lat * road_half_width)
	return out


func _facing(t: Vector3) -> Basis:
	var flat := Vector3(t.x, 0.0, t.z).normalized()
	return Basis.looking_at(flat, Vector3.UP)


## Distancia para elegir la muestra de carretera: horizontal, penalizando diferencias de altura grandes (así en un cruce
## a distinto nivel no se confunden el tramo de arriba y el de abajo).
func _near_dist2(a: Vector3, b: Vector3) -> float:
	var dy := maxf(absf(a.y - b.y) - 3.5, 0.0)
	return _flat_dist2(a, b) + dy * dy * 40.0


func _flat_dist2(a: Vector3, b: Vector3) -> float:
	var dx := a.x - b.x
	var dz := a.z - b.z
	return dx * dx + dz * dz


# --- Generación de la curva --------------------------------------------------

func _control_points() -> PackedVector3Array:
	return track.control_points


func _catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
			+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


func _generate_path() -> void:
	var ctrl := _control_points()
	var n := ctrl.size()
	var dense := PackedVector3Array()
	for i in n:
		var p0 := ctrl[(i - 1 + n) % n]
		var p1 := ctrl[i]
		var p2 := ctrl[(i + 1) % n]
		var p3 := ctrl[(i + 2) % n]
		for s in 40:
			dense.append(_catmull(p0, p1, p2, p3, s / 40.0))
	var cum := PackedFloat32Array([0.0])
	var total := 0.0
	for i in dense.size():
		total += dense[i].distance_to(dense[(i + 1) % dense.size()])
		cum.append(total)
	count = roundi(total / target_spacing)
	step = total / count
	length = total
	points.resize(count)
	var seg := 0
	for k in count:
		var target := k * step
		while seg < dense.size() - 1 and cum[seg + 1] < target:
			seg += 1
		var span := cum[seg + 1] - cum[seg]
		var f := (target - cum[seg]) / span if span > 0.0 else 0.0
		points[k] = dense[seg].lerp(dense[(seg + 1) % dense.size()], f)
	tangents.resize(count)
	rights.resize(count)
	turn.resize(count)
	min_y = INF
	for i in count:
		tangents[i] = (points[(i + 1) % count] - points[(i - 1 + count) % count]).normalized()
		var flat := Vector3(tangents[i].x, 0.0, tangents[i].z).normalized()
		rights[i] = flat.cross(Vector3.UP).normalized()
		min_y = minf(min_y, points[i].y)
	for i in count:
		var a := Vector3(tangents[i].x, 0.0, tangents[i].z).normalized()
		var b := Vector3(tangents[(i + 1) % count].x, 0.0, tangents[(i + 1) % count].z).normalized()
		turn[i] = a.signed_angle_to(b, Vector3.UP)


func _generate_alts() -> void:
	alts.clear()
	for sc in track.shortcuts:
		var a := Alt.new()
		a.height = float(sc.get("height", 0.0))
		a.ia = clampi(int(float(sc["fa"]) * count), 0, count - 1)
		a.ib = clampi(int(float(sc["fb"]) * count), a.ia + 5, count - 1)
		var mids: PackedVector3Array = sc["pts"]
		var ctrl := PackedVector3Array()
		ctrl.append(points[a.ia])
		for q in mids:
			ctrl.append(Vector3(q.x, 0.0, q.z))
		ctrl.append(points[a.ib])
		var m := ctrl.size()
		var dense := PackedVector3Array()
		for i in m - 1:
			var p0 := ctrl[i - 1] if i > 0 else ctrl[0] * 2.0 - ctrl[1]
			var p3 := ctrl[i + 2] if i + 2 < m else ctrl[m - 1] * 2.0 - ctrl[m - 2]
			for k in 40:
				dense.append(_catmull(p0, ctrl[i], ctrl[i + 1], p3, k / 40.0))
		dense.append(ctrl[m - 1])
		var cum := PackedFloat32Array([0.0])
		var total := 0.0
		for i in range(1, dense.size()):
			total += dense[i].distance_to(dense[i - 1])
			cum.append(total)
		a.count = maxi(roundi(total / target_spacing), 8) + 1
		var st := total / (a.count - 1)
		a.length = total
		var seg := 0
		for k in a.count:
			var target := k * st
			while seg < dense.size() - 2 and cum[seg + 1] < target:
				seg += 1
			var span := cum[seg + 1] - cum[seg]
			var f := clampf((target - cum[seg]) / span if span > 0.0 else 0.0, 0.0, 1.0)
			var q := dense[seg].lerp(dense[seg + 1], f)
			var u := float(k) / (a.count - 1)
			q.y = lerpf(points[a.ia].y, points[a.ib].y, u)
			a.points.append(q)
			a.s_map.append(lerpf(a.ia * step, a.ib * step, u))
		a.points[0] = points[a.ia]
		a.points[a.count - 1] = points[a.ib]
		a.half = BRIDGE_HALF if a.height > 0.0 else road_half_width
		if a.height > 0.0:
			_shape_bridge(a)
		else:
			_level_mouths(a)
		a.s_scale = (a.ib - a.ia) * step / maxf(total, 1.0)
		a.tangents.resize(a.count)
		a.rights.resize(a.count)
		a.turn.resize(a.count)
		for k in a.count:
			var prev := a.points[maxi(k - 1, 0)]
			var nxt := a.points[mini(k + 1, a.count - 1)]
			a.tangents[k] = (nxt - prev).normalized()
			var flat := Vector3(a.tangents[k].x, 0.0, a.tangents[k].z).normalized()
			a.rights[k] = flat.cross(Vector3.UP).normalized()
		for k in a.count - 1:
			var f0 := Vector3(a.tangents[k].x, 0.0, a.tangents[k].z).normalized()
			var f1 := Vector3(a.tangents[k + 1].x, 0.0, a.tangents[k + 1].z).normalized()
			a.turn[k] = f0.signed_angle_to(f1, Vector3.UP)
		if a.height > 0.0:   # el puente ocupa el lado contrario a hacia donde se va la carretera
			a.side = -signf((points[wrap_index(a.ia + 22)] - points[a.ia]).dot(rights[a.ia]))
			if a.side == 0.0:
				a.side = 1.0
		else:
			a.side = 1.0 if (a.points[mini(5, a.count - 1)] - points[a.ia]).dot(rights[a.ia]) > 0.0 else -1.0
		alts.append(a)


## Altura y distancia horizontal de la carretera principal junto a pos, buscando en las muestras i0..i1.
func main_probe(pos: Vector3, i0: int, i1: int) -> Dictionary:
	var best_d := INF
	var y := pos.y
	for i in range(i0, i1):
		var a := points[wrap_index(i)]
		var b := points[wrap_index(i + 1)]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var t := clampf(Vector2(pos.x - a.x, pos.z - a.z).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := Vector2(pos.x - a.x - ab.x * t, pos.z - a.z - ab.y * t).length()
		if d < best_d:
			best_d = d
			y = lerpf(a.y, b.y, t)
	return {"y": y, "d": best_d}


func _mouth_probe(a: Alt, k: int, pos: Vector3) -> Dictionary:
	if k * 2 < a.count:
		return main_probe(pos, a.ia - 12, a.ia + 60)
	return main_probe(pos, a.ib - 60, a.ib + 12)


## Mientras el atajo va pegado a la carretera sigue su altura; entre medias pasa suavemente de una a otra.
func _level_mouths(a: Alt) -> void:
	var ys := PackedFloat32Array()
	var far: Array[bool] = []
	for k in a.count:
		var p := _mouth_probe(a, k, a.points[k])
		ys.append(float(p["y"]) - MOUTH_SINK)
		far.append(float(p["d"]) > road_half_width * 2.0)
	var out := a.count / 2
	var back := a.count / 2
	for k in a.count:
		if far[k]:
			out = k
			break
	for k in range(a.count - 1, -1, -1):
		if far[k]:
			back = k
			break
	for k in a.count:
		var y := ys[k]
		if k > out and k < back:
			y = lerpf(ys[out], ys[back], smoothstep(0.0, 1.0, float(k - out) / (back - out)))
		a.points[k].y = y


## Puente alterno: a la entrada va en la mitad de la carretera del lado contrario a donde se desvía la principal, a su
## misma altura, y de ahí sube.
func _shape_bridge(a: Alt) -> void:
	var div := signf((points[wrap_index(a.ia + 22)] - points[a.ia]).dot(rights[a.ia]))
	if div == 0.0:
		div = -1.0
	var shift := rights[a.ia] * -div * (road_half_width - a.half)
	for k in a.count:
		var u := float(k) / (a.count - 1)
		var q := a.points[k] + shift * (1.0 - smoothstep(0.28, 0.5, u))
		var blend := smoothstep(0.03, 0.14, u)
		var base := q.y
		if u < 0.14:
			base = lerpf(float(_mouth_probe(a, k, q)["y"]) - MOUTH_SINK, q.y, blend)
		q.y = base + bridge_rise(u, a.height)
		a.points[k] = q


## Vértice de la superficie de un atajo a "lat" metros del centro en la muestra k (se ajusta a la carretera en las bocas).
func alt_vertex(a: Alt, k: int, lat: float) -> Vector3:
	var v := a.points[k] + a.rights[k] * lat
	var u := float(k) / (a.count - 1)
	if a.height > 0.0:
		if u < 0.14:
			var c: float = _mouth_probe(a, k, a.points[k])["y"]
			v.y += (float(_mouth_probe(a, k, v)["y"]) - c) * (1.0 - smoothstep(0.03, 0.14, u))
		return v
	var p := _mouth_probe(a, k, v)
	var w := 1.0 - smoothstep(road_half_width + 1.0, road_half_width * 2.0, float(p["d"]))
	v.y = lerpf(v.y, float(p["y"]) - MOUTH_SINK, w)
	return v


## Altura de un puente alterno en la fracción u: sube, va en llano, rampa final y (tras el borde) cae para el salto.
static func bridge_rise(u: float, h: float) -> float:
	if h <= 0.0:
		return 0.0
	if u < 0.2:
		return h * smoothstep(0.0, 0.2, u)
	if u < BRIDGE_LIP - 0.07:
		return h
	if u <= BRIDGE_LIP:
		return h + 1.4 * (u - (BRIDGE_LIP - 0.07)) / 0.07
	return (h + 1.4) * (1.0 - smoothstep(BRIDGE_LIP, 1.0, u))


## ¿El punto del muro principal cae dentro de un atajo (boca de salida o de entrada)? Ahí no va muro.
func _covered_by_shortcut(q: Vector3, i: int) -> bool:
	for a in alts:
		if a.height > 0.0:
			continue
		var from := -1
		if i >= a.ia - 6 and i <= a.ia + 45:
			from = 0
		elif i >= a.ib - 45 and i <= a.ib + 6:
			from = maxi(a.count - 46, 0)
		if from < 0:
			continue
		for k in range(from, mini(from + 45, a.count - 1)):
			var p := a.points[k]
			var ab := Vector2(a.points[k + 1].x - p.x, a.points[k + 1].z - p.z)
			var t := clampf(Vector2(q.x - p.x, q.z - p.z).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			if Vector2(q.x - p.x - ab.x * t, q.z - p.z - ab.y * t).length() < a.half + 0.25 and absf(q.y - p.y) < 3.0:
				return true
	return false


## ¿Hay que quitar entero el muro principal de ese lado en la muestra i por un puente alterno?
func _wall_gap(i: int, side: float) -> bool:
	for a in alts:
		if a.height > 0.0:   # puente: sin muro principal donde estorbaría a su carril (por debajo de la altura del muro)
			if i < a.ia - 3 or i > a.ib + 3:
				continue
			for e in [i, i + 1]:
				var q := points[wrap_index(e)] + rights[wrap_index(e)] * side * (road_half_width + 0.3)
				for k in a.count:
					var rise := a.points[k].y - q.y
					if rise > -2.0 and rise < wall_height + 0.8 and _flat_dist2(q, a.points[k]) < pow(a.half + 0.6, 2.0):
						return true
	return false


## Marcas viales: línea central discontinua y líneas de borde (solo visual, sobre el asfalto; no en puentes ni en el espacio).
func _build_markings(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray) -> void:
	if theme.floating and theme.rainbow:
		return
	var up := Vector3.UP
	var lift := up * 0.07
	var white := Color(0.92, 0.92, 0.9)
	var center_col := Color(0.95, 0.85, 0.3) if theme.id == &"circuito" or theme.id == &"industrial" else white
	var hw := road_half_width
	var edge := hw - 1.7
	for i in count:
		if bridge_hazard_at(i) != "" or not in_course(i):
			continue
		var j := (i + 1) % count
		# Bordes (continuos)
		for side in [-1.0, 1.0]:
			var a: Vector3 = points[i] + rights[i] * side * edge + lift
			var b: Vector3 = points[j] + rights[j] * side * edge + lift
			var wa: Vector3 = rights[i] * 0.2
			var wb: Vector3 = rights[j] * 0.2
			_quad(verts, norms, cols, a - wa, a + wa, b + wb, b - wb, up, white)
		# Central: 2 muestras de raya y 3 de hueco
		if i % 5 < 2:
			var ca: Vector3 = points[i] + lift
			var cb: Vector3 = points[j] + lift
			var wc: Vector3 = rights[i] * 0.2
			var wd: Vector3 = rights[j] * 0.2
			_quad(verts, norms, cols, ca - wc, ca + wc, cb + wd, cb - wd, up, center_col)


func _build_alt_geometry(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray,
		faces: PackedVector3Array) -> void:
	var up := Vector3.UP
	for a in alts:
		var hw := a.half
		var bridge := a.height > 0.0
		if bridge:   # poste a rayas donde empieza la barrera: marca dónde se separan las rutas
			var base := alt_vertex(a, 4, -a.side * (hw + 0.3))
			var w := a.rights[4] * 0.45
			var t := a.tangents[4] * 0.45
			for n in 6:
				var lo := base + up * (0.45 * n)
				var hi := lo + up * 0.45
				var color := Color(0.98, 0.78, 0.08) if n % 2 == 0 else Color(0.1, 0.1, 0.1)
				_quad(verts, norms, cols, lo - w - t, lo + w - t, hi + w - t, hi - w - t, -a.tangents[4], color)
				_quad(verts, norms, cols, lo - w + t, lo + w + t, hi + w + t, hi - w + t, a.tangents[4], color)
				_quad(verts, norms, cols, lo - w - t, lo - w + t, hi - w + t, hi - w - t, -a.rights[4], color)
				_quad(verts, norms, cols, lo + w - t, lo + w + t, hi + w + t, hi + w - t, a.rights[4], color)
		for k in a.count - 1:
			var j := k + 1
			if bridge and float(j) / (a.count - 1) > BRIDGE_LIP:
				continue   # hueco del salto
			if bridge and a.points[k].y - points[wrap_index(int(a.s_map[k] / step))].y > 1.5:
				var d := up * 0.7   # canto y panza del tablero
				var el: Vector3 = a.points[k] - a.rights[k] * (hw + 0.3)
				var er: Vector3 = a.points[k] + a.rights[k] * (hw + 0.3)
				var fl: Vector3 = a.points[j] - a.rights[j] * (hw + 0.3)
				var fr: Vector3 = a.points[j] + a.rights[j] * (hw + 0.3)
				var steel := Color(0.3, 0.22, 0.16)
				_quad(verts, norms, cols, el - d, er - d, fr - d, fl - d, Vector3.DOWN, steel.darkened(0.3))
				_quad(verts, norms, cols, el - d, el, fl, fl - d, -a.rights[k], steel)
				_quad(verts, norms, cols, er - d, er, fr, fr - d, a.rights[k], steel)
			# Superficie en 4 franjas para seguir la carretera principal en las bocas
			var deck := _road_colors[(k / 2) % 2]
			if bridge:
				deck = deck.lerp(Color(0.75, 0.45, 0.15), 0.35)   # el tablero se distingue del asfalto
			for n in 4:
				var la := -hw + hw * 0.5 * n
				var lb := la + hw * 0.5
				_quad(verts, norms, cols, alt_vertex(a, k, la), alt_vertex(a, k, lb), alt_vertex(a, j, lb), alt_vertex(a, j, la),
						up, deck, faces, true)
			var cc := _curb_colors[k % 2]
			var o := up * 0.03
			var probe := main_probe(a.points[k], a.ia - 12, a.ia + 60) if k * 2 < a.count else main_probe(a.points[k], a.ib - 60, a.ib + 12)
			if bridge or float(probe["d"]) > road_half_width * 1.5:   # sin bordillos pintados encima de la carretera
				for side in [-1.0, 1.0]:
					var e0 := alt_vertex(a, k, side * hw) + o
					var e1 := alt_vertex(a, j, side * hw) + o
					_quad(verts, norms, cols, e0, e0 - a.rights[k] * side, e1 - a.rights[j] * side, e1, up, cc)
			if bridge and k > a.count - 12:
				continue   # junto a la carretera principal no hay muros
			for side in [-1.0, 1.0]:
				var inner: bool = bridge and side != a.side   # barrera entre el puente y la carretera normal
				if inner and k < 4:
					continue
				var bi: Vector3 = alt_vertex(a, k, side * (hw + 0.3))
				var bj: Vector3 = alt_vertex(a, j, side * (hw + 0.3))
				var h := wall_height
				var color := _wall_color
				var di := bi
				var dj := bj
				if inner and k < 24:
					h = 1.4
					color = Color(0.98, 0.78, 0.08) if k % 2 == 0 else Color(0.1, 0.1, 0.1)
					di.y = minf(bi.y, float(main_probe(bi, a.ia - 12, a.ia + 60)["y"])) - 0.1
					dj.y = minf(bj.y, float(main_probe(bj, a.ia - 12, a.ia + 60)["y"])) - 0.1
				if bridge:
					_quad(verts, norms, cols, di, bi + up * h, bj + up * h, dj, -a.rights[k] * side, color, faces, true)
					continue
				for n in 4:
					var wa := bi.lerp(bj, n * 0.25)
					var wb := bi.lerp(bj, (n + 1) * 0.25)
					var mid := wa.lerp(wb, 0.5)
					if k < 45 or k > a.count - 46:
						var road := _mouth_probe(a, k, mid)
						if float(road["d"]) < road_half_width + 0.25 and absf(mid.y - float(road["y"])) < 3.0:
							continue
					_quad(verts, norms, cols, wa, wa + up * h, wb + up * h, wb, -a.rights[k] * side, color, faces, true)


# --- Geometría ---------------------------------------------------------------

func _tri(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray,
		a: Vector3, b: Vector3, c: Vector3, want: Vector3, color: Color,
		faces: PackedVector3Array = PackedVector3Array(), collide := false) -> void:
	# Godot: cara frontal = sentido horario visto desde delante -> la normal geométrica apunta al revés de "want".
	if (b - a).cross(c - a).dot(want) > 0.0:
		var t := b
		b = c
		c = t
	verts.append_array([a, b, c])
	norms.append_array([want, want, want])
	cols.append_array([color, color, color])
	if collide:
		faces.append_array([a, b, c])


func _quad(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray,
		a: Vector3, b: Vector3, c: Vector3, d: Vector3, want: Vector3, color: Color,
		faces: PackedVector3Array = PackedVector3Array(), collide := false) -> void:
	_tri(verts, norms, cols, a, b, c, want, color, faces, collide)
	_tri(verts, norms, cols, a, c, d, want, color, faces, collide)


func _build_geometry() -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var faces := PackedVector3Array()
	var hw := road_half_width
	var up := Vector3.UP
	for i in count:
		var j := (i + 1) % count
		if not in_course(i) or not in_course(j):
			continue
		var li := points[i] - rights[i] * hw
		var ri := points[i] + rights[i] * hw
		var lj := points[j] - rights[j] * hw
		var rj := points[j] + rights[j] * hw
		var hz := bridge_hazard_at(i)
		var road_col: Color = CircuitFeatures.deck_color(hz, i / 2) if hz != "" else _road_colors[(i / 2) % 2]
		if theme.floating and theme.rainbow and hz == "":
			road_col = Color.from_hsv(fposmod(float(i) * step / 420.0, 1.0), 0.85 if (i / 2) % 2 == 0 else 0.75, 0.72)
		_quad(verts, norms, cols, li, ri, rj, lj, up, road_col, faces, true)
		# Bordillos (solo visual)
		var cc := _curb_colors[i % 2]
		var o := up * 0.03
		_quad(verts, norms, cols, li + o, li + rights[i] + o, lj + rights[j] + o, lj + o, up, cc)
		_quad(verts, norms, cols, ri - rights[i] + o, ri + o, rj + o, rj - rights[j] + o, up, cc)
		# Muros a ambos lados (colisión), con la normal hacia la carretera
		for side in [-1.0, 1.0]:
			if _wall_gap(i, side):
				continue
			var bi: Vector3 = points[i] + rights[i] * side * (hw + 0.3)
			var bj: Vector3 = points[j] + rights[j] * side * (hw + 0.3)
			var inward: Vector3 = -rights[i] * side
			for n in 4:   # en trozos: el muro llega justo hasta donde empieza el atajo, sin huecos al vacío
				var wa := bi.lerp(bj, n * 0.25)
				var wb := bi.lerp(bj, (n + 1) * 0.25)
				if not _covered_by_shortcut(wa.lerp(wb, 0.5), i):
					_quad(verts, norms, cols, wa, wa + up * wall_height, wb + up * wall_height, wb, inward,
							_wall_color, faces, true)
	# Línea de meta a cuadros (y la de llegada en los recorridos abiertos)
	var cells := 10
	var cw := hw * 2.0 / cells
	for at in ([0, finish_i] if open else [0]):
		var t0 := Vector3(tangents[at].x, 0.0, tangents[at].z).normalized()
		for cx in cells:
			for row in 2:
				var base: Vector3 = points[at] - rights[at] * hw + rights[at] * cw * cx + t0 * (row - 1.0) + up * 0.05
				var color := Color.WHITE if (cx + row) % 2 == 0 else Color.BLACK
				_quad(verts, norms, cols, base, base + rights[at] * cw, base + rights[at] * cw + t0, base + t0, up, color)
	if open:   # muros de cierre en los dos extremos
		for at in [wrap_index(finish_i + RUNOFF), wrap_index(count - LEADIN)]:
			var a: Vector3 = points[at] - rights[at] * (hw + 0.3)
			var b: Vector3 = points[at] + rights[at] * (hw + 0.3)
			_quad(verts, norms, cols, a, a + up * wall_height * 1.6, b + up * wall_height * 1.6, b, tangents[at], _wall_color, faces, true)

	_build_markings(verts, norms, cols)
	_build_alt_geometry(verts, norms, cols, faces)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if GraphicsSettings.get_value("textures"):
		TextureLibrary.apply(mat, "asphalt", 0.35)   # grano y manchas en el asfalto
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)

	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_child(cs)
	add_child(body)
