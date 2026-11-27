class_name KartMaterials
extends RefCounted
## Material de los karts y personajes: sombreado "cel" (bandas de luz como en la portada) y, en calidad Alta, contorno
## oscuro tipo cómic (casco invertido que empuja cada vértice a lo largo de la normal suavizada guardada en CUSTOM0,
## ver MeshBuilder.build(true)). Calidad Baja: material normal sin coste extra.

const TOON := "
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
}
"

const OUTLINE := "
shader_type spatial;
render_mode unshaded, cull_front;
uniform float width = 0.03;
uniform vec4 line_color : source_color = vec4(0.05, 0.04, 0.08, 1.0);
void vertex() {
	VERTEX += CUSTOM0.xyz * width;
}
void fragment() {
	ALBEDO = line_color.rgb;
}
"

static var _toon: ShaderMaterial
static var _toon_outline: ShaderMaterial


## null = usar el material normal (calidad Baja).
static func get_material() -> Material:
	var level := int(GraphicsSettings.get_value("fx_level"))
	if level <= 0:
		return null
	if _toon == null:
		var sh := Shader.new()
		sh.code = TOON
		_toon = ShaderMaterial.new()
		_toon.shader = sh
		var osh := Shader.new()
		osh.code = OUTLINE
		var om := ShaderMaterial.new()
		om.shader = osh
		_toon_outline = _toon.duplicate()
		_toon_outline.next_pass = om
	return _toon_outline if level >= 2 else _toon
