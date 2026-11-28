class_name ItemFlame
extends ItemData
## Lanzallamas: dispara un chorro de fuego constante hacia adelante (o hacia atrás con "atrás" + ítem) durante
## "duration" segundos. Un rival que permanece en contacto con las llamas "burn_after" segundos acumulados se quema
## (efecto hit_effect). Salir del fuego enfría poco a poco.

@export var duration := 5.0
@export var reach := 10.0          ## alcance del chorro (m)
@export var width_start := 1.1     ## semiancho junto al kart (m)
@export var width_end := 3.0       ## semiancho en la punta (m)
@export var burn_after := 2.5      ## s de contacto para quemarse
@export var hit_effect: KartEffect


func use(kart: Kart, backwards: bool) -> void:
	var jet := FlameJet.new()
	jet.setup(self, kart, backwards)
	kart.get_parent().add_child(jet)
