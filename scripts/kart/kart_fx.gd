class_name KartFx
extends Node3D
## Efectos visuales de un kart con partículas de CPU (funcionan en el renderizador de compatibilidad):
## chispas y humo al derrapar, polvo de las ruedas (color según la pista), llama del turbo, polvo de aterrizaje
## y estallido al recibir un golpe. La cantidad depende de la calidad gráfica (GraphicsSettings "particles").
## Va dentro del nodo Model del kart (sigue al modelo, que está interpolado); -Z = adelante.

## Color del polvo de la pista actual (alfa 0 = sin polvo). Lo fija la carrera al montar la pista.
static var dust_color := Color(0.8, 0.8, 0.8, 0.0)

const REAR_Z := 0.85
const WHEEL_X := 0.72

var kart: Kart
var _amount_k := 1.0
var _spark: Array[CPUParticles3D] = []
var _smoke: Array[CPUParticles3D] = []
var _dust: Array[CPUParticles3D] = []
var _flame: CPUParticles3D
var _burst: CPUParticles3D
var _burn: CPUParticles3D
var _land_t := 0.0
var _ready_done := false

static var _soft_tex: GradientTexture2D


static func soft_texture() -> GradientTexture2D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_soft_tex = GradientTexture2D.new()
		_soft_tex.gradient = g
		_soft_tex.fill = GradientTexture2D.FILL_RADIAL
		_soft_tex.fill_from = Vector2(0.5, 0.5)
		_soft_tex.fill_to = Vector2(1.0, 0.5)
		_soft_tex.width = 64
		_soft_tex.height = 64
	return _soft_tex


func setup(k: Kart, human: bool) -> void:
	kart = k
	_amount_k = float(GraphicsSettings.get_value("particles")) * (1.0 if human else 0.5)
	var fx_level := int(GraphicsSettings.get_value("fx_level"))
	for side in [-1.0, 1.0]:
		var pos := Vector3(side * WHEEL_X, 0.2, REAR_Z)
		_spark.append(_emitter_sparks(pos))
		if fx_level >= 1:
			_smoke.append(_emitter_smoke(pos, Color(0.85, 0.85, 0.9, 0.55), 0.7, 1.4))
			_dust.append(_emitter_smoke(pos + Vector3(0, 0.05, 0), Color(1, 1, 1, 1), 0.9, 1.1))
	if fx_level >= 1:
		_flame = _emitter_flame()
		_burst = _emitter_burst()
	if kart != null and fx_level >= 1:   # fuego sobre el kart mientras está quemado
		_burn = FlameJet.make_fire(0.7, 28, 0.55, 3.5, 1.5, 0.9, 1.6)
		_burn.direction = Vector3(0, 1, 0.15)
		_burn.spread = 28.0
		_burn.position = Vector3(0, 0.7, 0.1)
		add_child(_burn)
		kart.fx.started.connect(func(d: KartEffect) -> void:
			if d.id == &"burn": _burn.emitting = true)
		kart.fx.ended.connect(func(d: KartEffect) -> void:
			if d.id == &"burn": _burn.emitting = false)
	if kart != null:
		kart.landed.connect(func(_t: float) -> void: _land_t = 0.3)
		kart.got_hit.connect(func(_a: Kart) -> void:
			if _burst != null:
				_burst.restart()
				_burst.emitting = true)


func _amount(base: int) -> int:
	return maxi(int(round(base * _amount_k)), 2)


func _emitter_sparks(pos: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = _amount(22)
	p.lifetime = 0.4
	p.local_coords = false
	p.emitting = false
	p.direction = Vector3(0, 1, 1)
	p.spread = 35.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -12.0, 0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.4
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	sm.radial_segments = 4
	sm.rings = 2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.disable_fog = true
	sm.material = mat
	p.mesh = sm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	add_child(p)
	return p


func _emitter_smoke(pos: Vector3, color: Color, life: float, grow: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = _amount(10)
	p.lifetime = life
	p.local_coords = false
	p.emitting = false
	p.direction = Vector3(0, 1, 0.3)
	p.spread = 30.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.1
	p.gravity = Vector3(0, 0.6, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 0.8
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, grow))
	p.scale_amount_curve = curve
	var qm := QuadMesh.new()
	qm.size = Vector2(0.7, 0.7)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = soft_texture()
	mat.disable_fog = false
	qm.material = mat
	p.mesh = qm
	var ramp := Gradient.new()
	ramp.set_color(0, color)
	ramp.set_color(1, Color(color.r, color.g, color.b, 0.0))
	p.color_ramp = ramp
	add_child(p)
	return p


func _emitter_flame() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = Vector3(0, 0.45, REAR_Z + 0.2)
	p.amount = _amount(40)
	p.lifetime = 0.2
	p.local_coords = false
	p.emitting = false
	p.direction = Vector3(0, 0.1, 1)
	p.spread = 12.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 5.5
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 1.1
	p.scale_amount_max = 1.8
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1.0))
	curve.add_point(Vector2(1, 0.2))
	p.scale_amount_curve = curve
	var qm := QuadMesh.new()
	qm.size = Vector2(0.55, 0.55)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = soft_texture()
	mat.disable_fog = true
	qm.material = mat
	p.mesh = qm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.95, 0.6, 1.0))
	ramp.add_point(0.4, Color(1.0, 0.5, 0.1, 0.8))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.8, 0.1, 0.05, 0.0))
	p.color_ramp = ramp
	add_child(p)
	return p


func _emitter_burst() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = Vector3(0, 0.9, 0)
	p.amount = _amount(28)
	p.lifetime = 0.5
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	p.emitting = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 180.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -9.0, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	sm.radial_segments = 4
	sm.rings = 2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.material = mat
	p.mesh = sm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.95, 0.5, 1.0))
	ramp.set_color(1, Color(1.0, 0.3, 0.1, 0.0))
	p.color_ramp = ramp
	add_child(p)
	return p


func _process(delta: float) -> void:
	if kart == null or not is_instance_valid(kart):
		return
	if not _ready_done:
		_ready_done = true
		setup(kart, not kart.is_bot)   # is_bot lo asigna la carrera después de crear el kart
	_land_t = maxf(_land_t - delta, 0.0)
	var grounded := kart.grounded
	var drifting := kart.drifting and grounded
	var speed := absf(kart.forward_speed)
	var spark_on := drifting and kart.drift_level > 0
	var col := kart.get_drift_color(kart.drift_level) if spark_on else Color.WHITE
	for p in _spark:
		p.emitting = spark_on
		if spark_on:
			p.color = col
	for p in _smoke:
		p.emitting = drifting
	var dust_on := grounded and dust_color.a > 0.01 and (speed > 9.0 or _land_t > 0.0) and not drifting
	for p in _dust:
		p.emitting = dust_on
		if dust_on:
			p.color = dust_color
	if _flame != null:
		_flame.emitting = kart.is_boosting()
