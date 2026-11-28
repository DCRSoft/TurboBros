class_name Cups
extends RefCounted
## Las 8 copas: cada una son 4 pistas seguidas del catálogo (en orden numérico). Una copa se puede jugar cuando existen sus
## 4 pistas; las demás se anuncian como próximas.

const NAMES: Array[String] = ["Chispa", "Pistón", "Nitro", "Titán", "Vórtice", "Trueno", "Apocalipsis", "Leyenda"]
const SIZE := 4


static func count() -> int:
	return NAMES.size()


static func title(i: int) -> String:
	return "Copa %s" % NAMES[i]


static func tracks(i: int) -> Array[TrackData]:
	var all := DataCatalog.tracks()
	var out: Array[TrackData] = []
	for k in range(i * SIZE, (i + 1) * SIZE):
		if k < all.size():
			out.append(all[k])
	return out


static func is_available(i: int) -> bool:
	return i >= 0 and i < count() and tracks(i).size() == SIZE
