class_name FlameJet
extends Node3D
## Chorro de llamas del lanzallamas: sigue a su dueño y apunta hacia adelante o hacia atrás (la dirección se fija al
## usar el ítem, respecto al kart). Cuenta el contacto de cada rival dentro del cono; al llegar a burn_after se quema.
## En línea cada equipo cuenta solo el contacto de SUS karts (take_hit ignora a los remotos), igual que el resto de ataques.

var data: ItemFlame
var owner_kart: Kart
var backwards := false

var _t := 0.0
var _exposure := {}   ## instance_id del kart -> s de contacto acumulados (negativo = enfriándose tras quemarse)
var _fire: CPUParticles3D
var _core: CPUParticles3D


func setup(d: ItemFlame, k: Kart, back: bool) -> void:
	data = d
	owner_kart = k
	backwards = back


func _ready() -> void:
	_place()   # ya dentro del árbol (antes, orientar el nodo daba error)
	_fire = make_fire(0.8, 80, 0.7, 14.0, 9.0, 1.2, 2.2, true)
	_core = make_fire(0.45, 45, 0.45, 12.0, 4.0, 0.8, 1.4, true)
	_fire.spread = 15.0   # se abre en cono (de frente o de espaldas se ve como un abanico, no como una línea)
	_core.spread = 8.0
	_core.draw_order = CPUParticles3D.DRAW_ORDER_INDEX
	add_child(_fire)
	add_child(_core)
	_fire.emitting = true
	_core.emitting = true
	AudioManager.play(&"boost", 0.4)


func _dir() -> Vector3:
	var f := owner_kart.get_forward()
	f.y = 0.0
	f = f.normalized()
	return -f if backwards else f


func _place() -> void:
	var d := _dir()
	var origin := owner_kart.sphere.global_position + d * 1.3 + Vector3.UP * 0.5
	global_position = origin
	if absf(d.dot(Vector3.UP)) < 0.99:
		look_at(origin + d, Vector3.UP)   # -Z del nodo = dirección del chorro


func _physics_process(delta: float) -> void:
	if owner_kart == null or not is_instance_valid(owner_kart):
		queue_free()
		return
	_t += delta
	_place()
	if _t >= data.duration:
		_fire.emitting = false
		_core.emitting = false
		if _t >= data.duration + 0.8:
			queue_free()
		return
	var d := _dir()
	var origin := owner_kart.sphere.global_position
	for k in owner_kart.get_rivals():
		if k.net_remote:
			continue
		var rel := k.sphere.global_position - origin
		var along := rel.dot(d)
		var lat := absf(rel.dot(d.cross(Vector3.UP).normalized()))
		var half := lerpf(data.width_start, data.width_end, clampf(along / data.reach, 0.0, 1.0)) + 0.6
		var inside := along > 0.5 and along < data.reach and lat < half and absf(rel.y) < 3.0
		var id := k.get_instance_id()
		var e: float = _exposure.get(id, 0.0)
		if inside:
			e += delta
			if e >= data.burn_after:
				k.take_hit(owner_kart, data.hit_effect)
				e = -3.0   # no se vuelve a quemar mientras dura la quemadura
		else:
			e = minf(e + delta, 0.0) if e < 0.0 else maxf(e - delta * 0.8, 0.0)
		_exposure[id] = e


## Emisor de llamas (también lo usa el fuego sobre un kart quemado). Dirección local -Z.
static func make_fire(size: float, amount: int, life: float, speed_max: float, speed_min: float, s0: float, s1: float, local := false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(int(amount * float(GraphicsSettings.get_value("particles"))), 8)
	p.lifetime = life
	p.local_coords = local   # el chorro va "pegado" al kart; si no, el kart lo deja atrás al avanzar
	p.emitting = false
	p.direction = Vector3(0, 0.05, -1)
	p.spread = 9.0
	p.initial_velocity_min = speed_min
	p.initial_velocity_max = speed_max
	p.gravity = Vector3(0, 2.0, 0)
	p.scale_amount_min = s0
	p.scale_amount_max = s1
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = curve
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = KartFx.soft_texture()
	mat.disable_fog = true
	qm.material = mat
	p.mesh = qm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.95, 0.55, 0.95))
	ramp.add_point(0.35, Color(1.0, 0.55, 0.1, 0.8))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.7, 0.1, 0.02, 0.0))
	p.color_ramp = ramp
	return p
