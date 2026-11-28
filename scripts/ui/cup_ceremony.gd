class_name CupCeremony
extends SubViewportContainer
## Premiación animada de una copa: podio 3D donde van cayendo los karts (3.º, 2.º y 1.º), el campeón salta bajo un trofeo
## que gira, con confeti, fuegos artificiales y la cámara balanceándose. Por equipos, cada escalón es un equipo
## (representado por su mejor kart).

const STEP_X: Array[float] = [0.0, -3.6, 3.6]      ## 1.º al centro, 2.º a la izquierda, 3.º a la derecha
const STEP_H: Array[float] = [2.0, 1.35, 0.85]
const DROP_AT: Array[float] = [2.2, 1.3, 0.4]     ## segundo en que cae cada puesto
const TROPHY_AT := 2.9

var contenders: Array[Dictionary] = []
var elapsed := 0.0

var _vp: SubViewport
var _cam: Camera3D
var _karts: Array[Node3D] = []
var _tags: Array[Label3D] = []
var _trophy: Node3D
var _confetti: CPUParticles3D
var _next_firework := 2.6
var _landed := [false, false, false]


## Quiénes suben al podio (máx. 3): [{"title", "points", "look"}] de primero a tercero.
static func contenders_of(board: Scoreboard) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ranked := board.ranked()
	if not board.teams.is_empty():
		for t in board.team_ranking():
			var id: int = t[0]
			for p in ranked:
				if int(p["team"]) == id:
					out.append({"title": "Equipo %s" % GameSession.TEAM_NAMES[id], "points": int(t[1]), "look": p.get("look", {})})
					break
			if out.size() == 3:
				break
		return out
	for p in ranked:
		var look: Dictionary = p.get("look", {})
		var merged := false
		for c in out:   # conductor y artillero comparten kart
			if not look.is_empty() and c["look"] == look and c["points"] == int(p["points"]):
				c["title"] = "%s + %s" % [c["title"], p["name"]]
				merged = true
				break
		if not merged:
			if out.size() == 3:
				break
			out.append({"title": str(p["name"]), "points": int(p["points"]), "look": look})
	return out


func setup(board: Scoreboard) -> void:
	contenders = contenders_of(board)


func _ready() -> void:
	stretch = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.size = Vector2i(1280, 640)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.04, 0.04, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.55, 0.68)
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 28, 0)
	sun.light_energy = 0.95
	_vp.add_child(sun)
	for l in [[Vector3(-6, 5, 3), Color(0.3, 0.6, 1.0)], [Vector3(6, 5, 3), Color(1.0, 0.5, 0.2)]]:
		var omni := OmniLight3D.new()
		omni.position = l[0]
		omni.light_color = l[1]
		omni.light_energy = 1.1
		omni.omni_range = 14.0
		_vp.add_child(omni)
	_cam = Camera3D.new()
	_cam.fov = 45.0
	_vp.add_child(_cam)
	_build_stage()
	_build_trophy()
	_confetti = _make_confetti()
	_vp.add_child(_confetti)
	_animate(0.0)


func _mat(color: Color, metallic := 0.0, emissive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = 0.35 if metallic > 0.0 else 0.8
	if emissive:
		m.emission_enabled = true
		m.emission = color * 0.55
	return m


func _mesh(parent: Node, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _build_stage() -> void:
	var floor_mesh := CylinderMesh.new()
	floor_mesh.top_radius = 11.0
	floor_mesh.bottom_radius = 11.5
	floor_mesh.height = 0.4
	floor_mesh.radial_segments = 40
	_mesh(_vp, floor_mesh, _mat(Color(0.14, 0.14, 0.2)), Vector3(0, -0.2, 0))
	var ring := TorusMesh.new()
	ring.inner_radius = 10.4
	ring.outer_radius = 10.7
	_mesh(_vp, ring, _mat(Color(1.0, 0.6, 0.1), 0.0, true), Vector3(0, 0.05, 0))
	var colors := [Color(1.0, 0.78, 0.2), Color(0.8, 0.84, 0.92), Color(0.85, 0.5, 0.25)]
	for i in mini(contenders.size(), 3):
		var box := BoxMesh.new()
		box.size = Vector3(3.3, STEP_H[i], 3.0)
		_mesh(_vp, box, _mat(colors[i], 0.55), Vector3(STEP_X[i], STEP_H[i] * 0.5, 0))
		var num := Label3D.new()
		num.text = str(i + 1)
		num.font_size = 160
		num.pixel_size = 0.006
		num.outline_size = 30
		num.position = Vector3(STEP_X[i], STEP_H[i] * 0.5, 1.53)
		_vp.add_child(num)
		var look: Dictionary = contenders[i]["look"]
		var kart := Node3D.new()
		if not look.is_empty():
			var gunner: CharacterData = DataCatalog.character(look["gunner"]) if look.get("gunner", &"") != &"" else null
			kart.add_child(KartVisual.build(DataCatalog.vehicle(look["vehicle"]), DataCatalog.character(look["driver"]), gunner, look["color"]))
		_vp.add_child(kart)
		_karts.append(kart)
		var tag := Label3D.new()
		tag.text = "%s\n%d pts" % [contenders[i]["title"], contenders[i]["points"]]
		tag.font_size = 64
		tag.pixel_size = 0.0058
		tag.outline_size = 18
		tag.modulate = colors[i].lightened(0.35)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.position = Vector3(STEP_X[i], STEP_H[i] + 2.55, 0.2)
		_vp.add_child(tag)
		_tags.append(tag)


func _build_trophy() -> void:
	_trophy = Node3D.new()
	var gold := _mat(Color(1.0, 0.76, 0.18), 0.8, true)
	var base := BoxMesh.new()
	base.size = Vector3(0.7, 0.22, 0.7)
	_mesh(_trophy, base, _mat(Color(0.2, 0.12, 0.08)), Vector3(0, 0, 0))
	var stem := CylinderMesh.new()
	stem.top_radius = 0.1
	stem.bottom_radius = 0.18
	stem.height = 0.45
	_mesh(_trophy, stem, gold, Vector3(0, 0.33, 0))
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.55
	bowl.bottom_radius = 0.2
	bowl.height = 0.7
	_mesh(_trophy, bowl, gold, Vector3(0, 0.9, 0))
	for x in [-1.0, 1.0]:
		var handle := TorusMesh.new()
		handle.inner_radius = 0.18
		handle.outer_radius = 0.26
		_mesh(_trophy, handle, gold, Vector3(x * 0.58, 0.95, 0), Vector3(PI * 0.5, 0, 0))
	_trophy.visible = false
	_vp.add_child(_trophy)


func _particles(amount: int, life: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	p.mesh = q
	return p


func _make_confetti() -> CPUParticles3D:
	var p := _particles(220, 4.5, 0.16)
	p.position = Vector3(0, 8.5, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(8.0, 0.3, 3.0)
	p.direction = Vector3(0, -1, 0)
	p.spread = 40.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, -1.6, 0)
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -220.0
	p.angular_velocity_max = 220.0
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.25, 0.2))
	g.set_color(1, Color(0.3, 0.55, 1.0))
	g.add_point(0.33, Color(1.0, 0.85, 0.2))
	g.add_point(0.66, Color(0.35, 0.95, 0.45))
	p.color_initial_ramp = g
	p.emitting = false
	return p


func _firework() -> void:
	var p := _particles(60, 1.1, 0.2)
	p.one_shot = true
	p.explosiveness = 1.0
	p.position = Vector3(randf_range(-7.0, 7.0), randf_range(4.5, 7.0), randf_range(-4.0, -1.0))
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 4.5
	p.gravity = Vector3(0, -3.0, 0)
	p.color = Color.from_hsv(randf(), 0.75, 1.0)
	_vp.add_child(p)
	p.emitting = true
	get_tree().create_timer(1.6).timeout.connect(p.queue_free)


## Caída con rebote: 1 = aún arriba, 0 = posada.
static func drop_height(t: float) -> float:
	if t <= 0.0:
		return 1.0
	if t < 0.45:
		var k := t / 0.45
		return 1.0 - k * k
	if t < 0.75:
		return 0.09 * sin((t - 0.45) / 0.3 * PI)
	return 0.0


func _process(delta: float) -> void:
	elapsed += delta
	_animate(elapsed)
	if elapsed >= _next_firework:
		_next_firework += randf_range(0.5, 1.1)
		_firework()


func _animate(t: float) -> void:
	for i in _karts.size():
		var since: float = t - DROP_AT[i]
		var kart := _karts[i]
		kart.visible = since > 0.0
		_tags[i].visible = since > 0.6
		var y: float = STEP_H[i] + drop_height(since) * 9.0
		var turn := 0.0
		if i == 0 and since > 1.2:   # el campeón celebra: salta y gira
			var phase := fmod(since - 1.2, 2.4)
			y += absf(sin((since - 1.2) * PI / 0.6)) * 0.55
			if phase > 1.2:
				turn = TAU * smoothstep(1.2, 2.4, phase)
		kart.position = Vector3(STEP_X[i], y, 0)
		kart.rotation.y = PI - deg_to_rad(STEP_X[i] * 5.0) + turn
		if since > 0.45 and not _landed[i]:
			_landed[i] = true
			AudioManager.play(&"go" if i == 0 else &"pickup", 0.5)
	if _trophy != null and not _karts.is_empty():
		var since := t - TROPHY_AT
		_trophy.visible = since > 0.0
		_trophy.position = Vector3(0, STEP_H[0] + 3.55 + maxf(0.0, 1.0 - since) * 4.0 + sin(t * 2.4) * 0.12, -0.6)
		_trophy.rotation.y = t * 1.8
	if _confetti != null and t > 2.4 and not _confetti.emitting:
		_confetti.emitting = true
	if _cam != null:
		var near := smoothstep(0.0, 3.2, t)
		var sway := sin(t * 0.5) * 0.28
		var dist := lerpf(17.0, 12.5, near)
		_cam.look_at_from_position(Vector3(sin(sway) * dist, lerpf(6.5, 4.4, near), cos(sway) * dist), Vector3(0, 2.7, 0), Vector3.UP)
