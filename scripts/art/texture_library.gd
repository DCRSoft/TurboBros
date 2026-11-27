class_name TextureLibrary
extends RefCounted
## Texturas procedurales (ruido sin costuras) para dar grano al asfalto, al terreno y a la roca sin descargar nada.
## Se usan con mapeado triplanar en coordenadas del mundo, así que la malla no necesita UV. Se multiplican por el
## color por vértice: valores cercanos a 1 (grano suave, no cambian el tono). Solo en calidades con "textures".

static var _cache := {}


## kind: "asphalt" (grano fino + manchas), "ground" (hierba/arena: motas medianas), "rock" (manchas grandes).
static func grain(kind: String) -> ImageTexture:
	if not _cache.has(kind):
		_cache[kind] = _make(kind)
	return _cache[kind]


static func _make(kind: String) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	var lo := 0.78
	match kind:
		"asphalt":
			n.frequency = 0.22
			n.fractal_octaves = 4
			n.seed = 3
			lo = 0.74
		"rock":
			n.frequency = 0.05
			n.fractal_octaves = 3
			n.seed = 9
			lo = 0.7
		_:
			n.frequency = 0.1
			n.fractal_octaves = 3
			n.seed = 5
			lo = 0.8
	var img := n.get_seamless_image(128, 128, false, false, 0.2, true)
	img.convert(Image.FORMAT_L8)
	for y in img.get_height():
		for x in img.get_width():
			var v := img.get_pixel(x, y).r
			var c := lerpf(lo, 1.06, v)
			img.set_pixel(x, y, Color(c, c, c))
	img.convert(Image.FORMAT_RGB8)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Aplica la textura a un material con color por vértice (mapeado triplanar en coordenadas del mundo).
## scale = repeticiones por metro (0.12 = la textura se repite cada ~8 m).
static func apply(mat: StandardMaterial3D, kind: String, scale: float) -> void:
	mat.albedo_texture = grain(kind)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(scale, scale, scale)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
