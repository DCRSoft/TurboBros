class_name BotProfile
extends RefCounted
## Perfil de un bot: nivel de dificultad (afecta a todos igual) + personalidad (sale de los atributos del personaje).
## Todo son números 0..1 o factores; BotController los usa para conducir, elegir carril, derrapar, equivocarse y usar ítems.

enum Level { EASY, NORMAL, HARD, EXPERT }

const NAMES: Array[String] = ["Fácil", "Normal", "Difícil", "Experto"]

## Por nivel: skill (fracción de la velocidad máxima que se atreve a usar), mistakes (errores por minuto),
## drift (probabilidad de derrapar en una curva cerrada), shortcut (probabilidad de tomar un atajo), item_delay (multiplica
## el tiempo que tardan en usar un ítem), rubber (intensidad del ajuste dinámico), pads (usa zonas de turbo), line (línea
## ideal en curvas), aware (esquiva/adelanta a otros karts), boxes (va a por las cajas de ítems).
const TABLE := [
	{"skill": [0.72, 0.82], "mistakes": 5.0, "drift": 0.0, "shortcut": 0.15, "item_delay": 2.4, "rubber": 1.4, "pads": 0.2, "line": 0.0, "aware": 0.4, "boxes": 0.4},
	{"skill": [0.86, 0.95], "mistakes": 2.0, "drift": 0.55, "shortcut": 0.5, "item_delay": 1.2, "rubber": 1.0, "pads": 0.6, "line": 0.5, "aware": 0.7, "boxes": 0.7},
	{"skill": [0.94, 1.0], "mistakes": 0.8, "drift": 0.9, "shortcut": 0.78, "item_delay": 0.9, "rubber": 0.6, "pads": 0.9, "line": 0.85, "aware": 0.9, "boxes": 0.9},
	{"skill": [1.0, 1.05], "mistakes": 0.25, "drift": 1.0, "shortcut": 0.92, "item_delay": 0.6, "rubber": 0.3, "pads": 1.0, "line": 1.0, "aware": 1.0, "boxes": 1.0},
]

## Ritmo por nivel: multiplica velocidad máxima y aceleración del kart del bot (el jugador va a 1.0).
const PACE: Array[float] = [0.92, 1.0, 1.05, 1.11]
## Cuánta velocidad conserva en las curvas cerradas.
const CORNER: Array[float] = [0.68, 0.72, 0.76, 0.79]

var level := Level.NORMAL
var pace := 1.0
var corner := 0.74
var skill_min := 0.86
var skill_max := 0.95
var mistakes := 2.0
var drift := 0.5
var shortcut := 0.5
var item_delay := 1.2
var rubber := 1.0
var pads := 0.6
var line := 0.5
var aware := 0.7
var boxes := 0.7
# Personalidad (0..1)
var aggression := 0.5   ## ataca más con ítems, embiste y golpea a quien tiene al lado
var caution := 0.5      ## guarda escudos hasta que hacen falta y evita riesgos
var risk := 0.5         ## más atajos y derrapes
var clumsy := 0.3       ## se equivoca más


static func level_name(l: int) -> String:
	return NAMES[clampi(l, 0, NAMES.size() - 1)]


static func create(lvl: int, character: CharacterData) -> BotProfile:
	var p := BotProfile.new()
	p.level = clampi(lvl, 0, NAMES.size() - 1) as Level
	var t: Dictionary = TABLE[p.level]
	p.pace = PACE[p.level]
	p.corner = CORNER[p.level]
	p.skill_min = t["skill"][0]
	p.skill_max = t["skill"][1]
	p.mistakes = t["mistakes"]
	p.drift = t["drift"]
	p.shortcut = t["shortcut"]
	p.item_delay = t["item_delay"]
	p.rubber = t["rubber"]
	p.pads = t["pads"]
	p.line = t["line"]
	p.aware = t["aware"]
	p.boxes = t["boxes"]
	if character != null and character.stats != null:
		var s := character.stats
		p.aggression = clampf(0.45 + s.hit_power * 0.025 + s.weight * 0.012, 0.1, 0.95)
		p.caution = clampf(0.5 - s.speed * 0.02 + s.weight * 0.01, 0.1, 0.9)
		p.risk = clampf(0.45 + s.speed * 0.02 + s.drift * 0.02, 0.1, 0.95)
		p.clumsy = clampf(0.3 - s.handling * 0.03 - s.drift * 0.012, 0.0, 0.8)
	# La personalidad matiza lo que ofrece el nivel
	p.shortcut = clampf(p.shortcut * lerpf(0.6, 1.3, p.risk), 0.0, 0.98)
	p.mistakes *= lerpf(0.5, 1.8, p.clumsy)
	return p
