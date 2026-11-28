class_name ItemNuke
extends ItemData
## Misil nuclear: busca a quien va en primer lugar (si lo lanza el primero, al segundo). Solo se evita con el ESCUDO
## activo en el momento del impacto o escapando con un potenciador largo de velocidad de ítem (COHETE) cuando ya está
## cerca. Ni estrella, fantasma, orbitales, burbuja, turbos cortos, derrape o zonas de turbo lo detienen.

@export var hit_effect: KartEffect
@export var splash_effect: KartEffect          ## a los rivales que estén junto al objetivo (se defienden como siempre)
@export var splash_width_frac := 0.6          ## radio de la explosión como fracción del ancho de la pista (0.6 = 60 %)
@export var speed := 75.0                      ## m/s mientras recorre la pista
@export var min_race_time := 25.0              ## no sale en las cajas antes de este segundo de carrera


func use(kart: Kart, _backwards: bool) -> void:
	var m := NukeMissile.new()
	m.setup(self, kart)
	kart.get_parent().add_child(m)
