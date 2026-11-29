# TurboBros

Juego de karts arcade 3D low poly para Windows (Godot 4, GDScript, renderizador Compatibility).
Hasta 8 jugadores locales con mandos USB/Bluetooth; en Android, además, uno con la pantalla táctil.

**Licencias:** el código es MIT (ver `LICENSE`). Las imágenes y los personajes (nombres, diseños, descripciones) son © DCRSoft, **todos los derechos reservados** (ver `LICENSE-ASSETS.md`).

> Repositorio público: nunca subir tokens, claves ni datos personales. Assets de terceros: registrar en `CREDITS.md`.

## Ejecutar
1. Abrir la carpeta con Godot 4.7 (`project.godot`) y pulsar F5.
2. Controles del hito 1:
   - **Mando (esquema Xbox)**: stick izq. girar · **A** (o RT) acelerar · **Y** (o LT) reversa/freno · **B** ítem · **X** mirar atrás · **LB/RB** derrapar (salto + derrape, con el stick inclinado) · Start pausa.
   - **Teclado** (control adicional, se puede combinar con mandos y con otros teclados): J1 = WASD + Shift (derrape) + Espacio (ítem) + Q/E (golpes del artillero) + C (mirar atrás); J2 = flechas + L (derrape) + K (ítem) + J/; (golpes) + / (mirar atrás). R = reiniciar. **P / Esc / Start = pausa**.

## Pantalla dividida (hito 2)
- **F1–F4**: número de karts (1 a 4). 2 = arriba/abajo, 3–4 = cuadrícula 2×2.
- **[ y ]**: escala de render por vista (0.25–1.0). Con ventana 1280×720 y 4 vistas a escala 1.0 son ≈0.91 M píxeles internos.
- Asignación provisional de dispositivos por orden: mandos conectados, luego teclado J1 (WASD + Shift) y J2 (flechas + L). Karts sin dispositivo quedan inactivos. El lobby llega en el hito 3.
- Cada kart tiene su `SubViewport` (mismo mundo 3D) con su cámara y se dibuja en un `TextureRect`.

## Autotest sin interfaz
```powershell
Godot_console.exe --headless --path . res://scenes/debug/selftest.tscn
```
Devuelve código 0 si pasan aceleración, derrape (niveles 1-3 + turbo), rampa con mini turbo de aterrizaje, frenado y versión.

## Estructura
| Carpeta | Contenido |
|---------|-----------|
| `scripts/input` | `KartControls`, `Seat` (rol SOLO/DRIVER/GUNNER), `KartController` (humano, bots, red) |
| `scripts/autoload` | `GameVersion` (lee `VERSION`), `InputManager` (mandos/teclado/táctil → controles), `TouchControls` (botones en pantalla) |
| `scripts/kart` | `Kart` (física esfera arcade, derrape, mini turbos), `ChaseCamera` |
| `scripts/data` + `data/` | Recursos `.tres`: `KartStats`, `CharacterData` (color del 3.er turbo) |
| `scenes/tracks` | Pista de prueba con rampas |

## Versionado
El único archivo de versión es `VERSION` (semver). Releases con etiqueta `vX.Y.Z` (hito 7: GitHub Actions + actualizador).

## Medición de rendimiento
Tras cada hito, anotar FPS en `docs/PERFORMANCE.md`.

## Lobby y 2 jugadores por kart (hito 3)
El juego arranca en el lobby. Cada jugador se une pulsando su botón: **A** (mando), **Espacio** (teclado J1) o **K** (teclado J2).
- Reparto automático: 1=1, 2=1+1, 3=1+1+1, 4=1+1+1+1, 5=1+2+2, 6=2+2+2, 7=1+2+2+2, 8=2+2+2+2 (máx. 4 karts humanos, 2 asientos por kart).
- **Izq/Der** cambia de kart (máx. 2 por kart), **Y / E / ;** intercambia conductor y artillero, **B / Q / J** sale, **Start** o **Enter** inicia. Al entrar o salir alguien se reparte de nuevo.
- Conductor: gira, acelera, frena, derrapa. Artillero: ítems y golpes laterales (LB/RB en mando; Q/E en teclado J1; J/; en J2). Jugador solo: ítem + dirección golpea (en el hito 4 solo sin ítem).
- Los golpes empujan lateralmente a los karts cercanos (provisional; el sistema de efectos llega en el hito 4). **Esc** vuelve al lobby.

## Ítems y efectos (hito 4)
- **Cajas de ítems** en la pista de prueba: al tocarlas, ruleta de 1 s y el ítem sale según tu posición (los últimos reciben opciones más fuertes; el 1.º nunca recibe cohete, estrella, etc.).
- **Usar ítem**: botón B (mando), Espacio (J1), K (J2). Con "atrás" (stick abajo / S / ↓) los ataques salen hacia atrás y las trampas se colocan 3 m detrás; sin él, hacia adelante (trampas a 6 m).
- **Sin ítem en mano**, el artillero (o jugador solo con botón de ítem + dirección) golpea a los lados.
- 24 ítems: velocidad (turbo, triple turbo, cohete), defensa (escudo, orbitales, burbuja reflectante), ataque (recto, rebotador, teledirigido, bomba de área, ola de choque, lanzallamas: chorro de fuego 5 s hacia adelante o atrás; 2,5 s de contacto = quemado), trampas (aceite, clavos, caja falsa, barrera, mina; sin soltar hacen de escudo trasero), invencibilidad (estrella, fantasma, gigante) y caos (tinta, controles invertidos, ralentizar a los de delante, intercambio de posición).
- **Un único sistema de efectos** (`KartEffect` + `KartEffects`): turbos, giros, escudos, tinta... son recursos `.tres` en `data/effects/`. Los turbos de derrape y aterrizaje también pasan por él.
- **Añadir un ítem nuevo = crear un `.tres`** en `data/items/` (subclases `ItemSelfEffect`, `ItemProjectile`, `ItemTrap`, `ItemChaos`, `ItemSwap`); el catálogo lo detecta solo. `tools/generate_data.gd` regenera los valores iniciales:
```powershell
Godot_console.exe --headless --path . --script tools/generate_data.gd
```
- Todos los ataques entran por `Kart.take_hit` (compañeros/fantasma → reflejo → inmunidad → guardias → trampa trasera → efecto). Equipos y fuego amigo ya están soportados (`team`, `friendly_fire`); los equipos se asignan en el hito 5.
- La clasificación es provisional (avance hacia -Z); en el hito 5 pasa a vueltas y checkpoints.

## Carrera, bots y equipos (hito 5)
Flujo: **menú principal → lobby → carrera → resultados → lobby**.
- **Circuito**: generado por código desde una curva cerrada (`scripts/race/circuit.gd`, ≈920 m, carretera con muros y línea de meta). La misma curva mide el progreso/vueltas y guía a los bots. La pista de pruebas anterior sigue en `scenes/tracks/test_track.tscn` (la usa el autotest).
- **Carrera** (`RaceManager`): cuenta atrás 3-2-1 con los karts congelados, vueltas (1-9), clasificación en vivo, aviso de contramano, reaparición si te caes (o con **R**), y resultados con puntos por puesto (15, 12, 10, 8, 6, 4, 3, 2). El progreso no deja "saltarse" tramos.
- **Bots** (`BotController`): siguen la curva con un punto de mira, frenan en curvas cerradas, usan ítems con reglas sencillas y se desatascan solos. Piensan a 20 Hz y escalonados entre sí (poca CPU). Hasta 8 karts en pantalla (4 humanos + 4 bots); los bots no tienen vista.
- **Equipos**: Arriba/Abajo en el lobby cambia el equipo de tu kart (Rojo, Azul, Verde, Amarillo; máx. 4 karts por equipo). Los bots equilibran los equipos. Los resultados suman puntos por equipo. **Sin fuego amigo** por defecto (activable con Select/F).
- **Lobby**: LB/RB o `-`/`+` = nº de bots · LT/RT o `[` `]` = vueltas · Select o `F` = fuego amigo · Start/Enter = iniciar · Esc = menú.
- Al terminar, un kart humano pasa a piloto automático. La carrera acaba cuando llegan todos los humanos o 25 s después del primero; los que no llegan puntúan por progreso.

Autotest de carrera (1 humano en piloto automático + 3 bots, 2 vueltas):
```powershell
Godot_console.exe --headless --path . res://scenes/debug/race_selftest.tscn
```

## Física y estabilidad
- El proyecto usa **Jolt Physics** (`physics/3d/physics_engine`): con el motor anterior las mallas de colisión del circuito hacían rebotar el kart (≈8 % del tiempo en el aire, ±7 m/s de velocidad vertical); con Jolt 0 % y ±2 m/s.
- `scenes/debug/stability_probe.tscn` conduce un kart una vuelta y falla si vuelve el rebote:
```powershell
Godot_console.exe --headless --path . res://scenes/debug/stability_probe.tscn
```
- Derrape: el lado hacia el que giras mantiene el cierre de siempre; con el stick al lado contrario el derrape se abre mucho (gira ≈ 20 % del cerrado).

## Vehículos, personajes y equilibrio (hito 6)
- Tras el lobby hay una **pantalla de selección**: cada jugador elige su **personaje** (Izq/Der) y el jugador solo o el conductor elige el **vehículo** (Arriba/Abajo). A/confirmar = listo; cuando todos lo están, arranca la carrera. Muestra las estadísticas finales del kart en vivo.
- **6 vehículos** (`data/vehicles/`: Chatarrero, Azulón, Relámpago, Escorpión, Tanque, Cohete) y **22 personajes** (`data/characters/`: DranCr, ClarStar, FerChaos, EnD, Agnelopolus y PoleWar de la portada, más Grunk, Zorp, Xyla, Ojón, Tornillo, Huesos, Gloop, Brasa, Fungo, Kraki, iLLiDan, hit0m1, ChaneKill, ElCriS, ElpeTr y BoliZauR). Añadir un `.tres` = opción nueva.
- **Estadísticas** (% sobre la base): velocidad, aceleración, manejo, peso, derrape, fuera de pista, fuerza de golpe y rapidez con ítems. Kart final = vehículo + personaje + **sinergia** (a cada personaje le gustan o le sientan mal ciertos vehículos). *Fuera de pista* se activará cuando haya superficies; el circuito actual tiene muros.
- **Kart de 2 jugadores**: el conductor aporta manejo y estadísticas de conducción; el artillero aporta fuerza de golpe, rapidez con ítems y la mitad de su peso. Llevar dos personas cuesta -2 % de velocidad y -3 % de aceleración.
- **Rapidez con ítems** acorta la ruleta y la espera entre usos; **peso** reduce lo que te empuja un golpe. El color del 3.er mini turbo sigue saliendo del personaje del conductor.
- **Equilibrio**: `tools/balance.gd` calcula TODAS las combinaciones (96 en solitario y 1440 con artillero), marca las que se salen de ±15 % del promedio y escribe `docs/BALANCE.md`:
```powershell
Godot_console.exe --headless --path . --script tools/balance.gd -- --write
```
  Resultado actual: ninguna marcada; diferencia mejor/peor 5.8 % (solo) y 8.8 % (con artillero).
- Los datos se regeneran con `tools/generate_data.gd` (también crea vehículos y personajes).
- La portada (`assets/ui/cover.jpg`) se muestra en el menú principal pero **no está en el repositorio** hasta decidir su licencia (ver `CREDITS.md`).

## Calidades gráficas, sonido, exportación y actualizaciones (hito 7)
**Opciones** (menú principal): calidad Alta / Media / Baja, escala máxima de render, auto-ajuste de escala, FPS desbloqueados, pantalla completa y volúmenes. Se guardan en `user://settings.cfg`. En el primer arranque la calidad se elige según la GPU (Intel UHD → Baja, Iris Xe/Arc → Media, el resto → Alta).

| | Baja | Media | Alta |
|---|---|---|---|
| Sombras | tipo blob (sin sombras reales) | reales hasta 35 m | reales hasta 90 m |
| Antialiasing | ninguno | FXAA | MSAA 2x + FXAA |
| Post-procesado | ninguno | tono | brillo + tono |
| Distancia de dibujado / LOD | 160 m / x4 | 320 m / x2 | 700 m / x1 |
| Presupuesto de píxeles (todas las vistas) | ≈0,9 M | ≈1,6 M | sin límite |
| Escala base | 0,75 | 0,90 | 1,0 |

- Mismos modelos en las tres calidades. Con 4 vistas en 1080p la calidad Baja renderiza ≈900.000 píxeles internos en total.
- **Auto-ajuste**: si los FPS bajan de 60 durante 2 s seguidos, la escala baja un 5 % (mínimo 40 %); tras 20 s estables vuelve a subir despacio.
- **Sonido**: efectos sintetizados por código (propios, sin licencias de terceros) y motor con tono según la velocidad. Música: pendiente.
- **Exportar y publicar**: `docs/UPDATES.md` (flujo de GitHub Actions por etiqueta `vX.Y.Z`, zip + SHA-256, actualizaciones automáticas y evaluación de Velopack). Probar el export en local: `powershell -File tools/export_local.ps1`.
- Para medir FPS en otro equipo: `git clone`, abrir con Godot 4.7.2, jugar con F4 (4 vistas) y anotar el FPS (HUD arriba a la izquierda) en `docs/PERFORMANCE.md`.

## Teclado y multijugador en línea (hito 8)
- **Teclado como control adicional**: dos esquemas (J1: WASD + Shift/Espacio/Q/E; J2: flechas + L/K/J/;) que se unen al lobby igual que un mando (Espacio / K), se pueden mezclar con mandos y sirven para conducir, usar ítems y golpear. Los menús también se manejan con teclado.
- **En línea** (menú principal → En línea): multijugador de alto nivel de Godot sobre **ENet**; **1 o 2 jugadores por PC con una sola vista**, hasta 8 karts con bots. Entradas separadas de la lógica: en red solo viaja el estado de cada kart (~20 Hz), los ataques se replican como eventos y cada PC resuelve los impactos de sus propios karts. Detalles, limitaciones y cómo abrir el puerto UDP 24680 en `docs/ONLINE.md`.
- Prueba de red real (anfitrión + cliente en dos procesos, carrera completa, resultados idénticos): `powershell -File tools/net_test.ps1`.
- Sonido más suave: motor grave sin diente de sierra, volúmenes por defecto 50 % (efectos) y 20 % (motor), ajustables en Opciones.

## Arte: personajes y vehículos (hito 7)
Todo el arte 3D se **genera por código** (low poly, color por vértice, sin texturas ni assets de terceros): `scripts/art/` (`MeshBuilder`, `CharacterModel`, `VehicleModel`, `KartVisual`). Cada figura es **una sola malla** y cada kart son 3 mallas en total (vehículo + conductor + artillero), compartidas entre karts: barato para el i3.
- **20 personajes con mucha variedad** (11 especies: humanos, ogro, gris alienígena, insectoide, cíclope, robot, esqueleto, slime, dragona, hongo y kraken). Los de la portada tienen su aspecto: **DranCr** (marrón, casco de púas) con **ClarStar** (coletas rosas); **FerChaos** (casco dorado y trenzas) con **EnD** (armadura azul, visor y rifle de rayos); **Agnelopolus** (rojo, casco integral y barba) con **PoleWar** (pelo morado y ametralladora giratoria). Segunda tanda: **iLLiDan** con **hit0m1** y **ChaneKill** con **ElCriS**. En un kart de 2, la pareja original recibe un pequeño bono.
- **6 vehículos** con modelo propio: Chatarrero (púas y escapes), Azulón, Relámpago (aleta), Escorpión (cola y pinzas), Tanque (camión de ruedas enormes) y Cohete.
- La selección de personaje y la sala en línea muestran una **vista previa 3D giratoria** del kart con su conductor y artillero.
- Imágenes: `docs/art/` (`personajes.png`, `vehiculos.png`, `parejas.png`, `seleccion.png`, `carrera.png`, `carrera_duo.png`). Se regeneran con `res://scenes/debug/art_sheet.tscn`, `select_shot.tscn` y `race_shot.tscn` (necesitan render, no `--headless`).
- Añadir un personaje: editar `tools/generate_roster.gd` (estadísticas + `look`) y ejecutar `Godot_console.exe --headless --path . --script tools/generate_roster.gd`; luego `tools/balance.gd`.
- Licencia: los diseños de personajes y las imágenes son © DCRSoft, todos los derechos reservados (`LICENSE-ASSETS.md`); el código generador es MIT.

## Pausa y mirar atrás
- **Pausa**: **Start** (mando), **P** o **Esc** durante la carrera. En local congela todo (física, bots, cuenta atrás y tiempo) y ofrece *Continuar*, *Reiniciar carrera*, *Volver al lobby* y *Menú principal*. **En línea** no puede congelar a los demás: el menú se abre pero la carrera sigue (opciones *Continuar* y *Salir de la partida*). Cualquier jugador puede abrirla y cerrarla.
- **Mirar atrás** (mantener): **X** en el mando, **C** (teclado J1) o **/** (teclado J2). La cámara pasa por delante del kart y mira hacia lo que viene detrás, con un aviso en pantalla; al soltar vuelve a la normal. Funciona para cualquiera de los dos jugadores de un kart y en pantalla dividida cada vista es independiente.
- Capturas en `docs/art/` (`carrera_pausa.png`, `carrera_atras.png`).

## Ítems: iconos, modelos y reglas (hito 7)
- **HUD del ítem** (arriba al centro de cada vista): icono grande en un marco del color del ítem, nombre, insignia de usos (x3), ruleta animada al recogerlo, y pista "↓ + ítem: hacia atrás" en proyectiles y trampas. A su derecha, los **efectos activos** como fichas con su temporizador (verde = a favor, rojo = en contra; los orbitales muestran sus cargas).
- **23 iconos vectoriales** dibujados por código (`scripts/ui/item_icons.gd`) y **modelos 3D low poly** de la caja de ítems (cubo de cristal con marco dorado y "?" flotante), misil recto y teledirigido, bola rebotadora, bomba con mecha, aceite, clavos, caja falsa (naranja con "!"), barrera y mina (`scripts/art/item_models.gd`). La trampa que llevas como escudo se ve detrás del kart. Imágenes: `docs/art/items_iconos.png`, `items_modelos.png`, `carrera_hud.png`.
- **Reglas**: lo que afecta "a todos" (bomba, ola de choque, mina, tinta, controles invertidos...) **no afecta a quien lo lanza** ni, **sin fuego amigo**, a su equipo; con fuego amigo sí afecta a los compañeros (nunca al lanzador). Los dueños pisan sus propias trampas sin activarlas.
- La ayuda de controles de la pantalla se oculta a los 14 s de carrera.

## Pistas y paisaje
Diez pistas inspiradas en el cartel de diseños del proyecto (trazados calcados de los mapas de `F:Devpistas.png` (curvas a izquierda y derecha equilibradas) en `tools/generate_tracks.gd`, 1,9-2,3 km y ~70-95 s por vuelta), cada una con su tema visual y todo generado por código (sin descargas ni licencias):

| Pista | Tema | Decorado |
|---|---|---|
| 1 Costa Tropical | costa | palmeras, faro, arena |
| 2 Ciudad Neón | neón (noche) | rascacielos con neones, curbs cian/magenta |
| 3 Bosque Salvaje | bosque | pinos, cabañas, rocas |
| 4 Circuito Internacional | circuito | gradas, árboles |
| 5 Volcán en Erupción | volcán | agujas de lava, cielo rojizo |
| 6 Autódromo del Desierto | desierto | cactus, palmeras, ruinas |
| 7 Ciudad Industrial | industrial | depósitos, chimeneas |
| 8 Montaña Nevada | nieve | pinos nevados, cristales de hielo |
| 9 Autódromo Extremo | circuito | gradas, laberinto interior de curvas |
| 10 Gran Premio Fantasía | fantasía | cristales y hongos gigantes |

Aún **no** hay puentes/cruces, atajos, rampas, túneles ni zonas de turbo del cartel: el circuito es una curva cerrada sin cruces (el progreso y los bots dependen de ello).

- **Datos**: una pista es un `.tres` (`data/tracks`, `TrackData`: puntos de control de una curva cerrada, anchura, tema, vueltas) y un tema es otro (`data/themes`, `ThemeData`: cielo, niebla, luz, colores del terreno y la carretera, montañas, decorado con densidad por hectárea). Se generan con `tools/generate_tracks.gd`; añadir un `.tres` = pista nueva.
- **Paisaje** (`scripts/race/scenery.gd`): terreno de baja resolución en trozos de ~100 m (más bajo que la carretera junto a ella y con colinas al alejarse, color por altura/pendiente/nieve), anillo de montañas lejanas, decorado en `MultiMesh` por trozo y tipo (`scripts/art/prop_models.gd`, 17 modelos de <260 triángulos), banderines/neumáticos/farolas a pie de pista, arco de meta con "META" y cielo/niebla/sol del tema. Es solo visual: la colisión sigue siendo la carretera y sus muros.
- **Calidad gráfica**: Baja/Media/Alta cambian el tamaño de celda del terreno (10/7/6 m), la distancia de dibujado del terreno y del decorado (260/480/800 m y 130/230/400 m) y la densidad del decorado (0,3/0,65/1,0); la niebla se ajusta a esa distancia para que no se vea el corte.
- **Elegir pista**: en la pantalla de pista, tras elegir personajes y karts (ya no se elige en el lobby); en la sala en línea la elige el anfitrión (**T** / X) y viaja en la especificación de la carrera. Las vueltas se ajustan a las de la pista.
- **Pruebas**: `selftest` valida los datos, el radio de curva, que el terreno no tape la carretera, que no haya decorado sobre la calzada, la densidad por calidad y la elección de pista; `scenes/debug/scenery_probe.tscn` corre 1 vuelta con IA en cada pista. Capturas: `race_shot.tscn -- --track=03_cumbre [--far|--aerial]` → `docs/art/carrera_*.png`.

Además: el orden de personajes en la selección es DranCr primero y el resto alfabético, y por defecto hay el máximo de bots (se deja de rellenar solo cuando se cambia a mano).

## Selección, memoria de sesión, arranque y minimapa
- **Flujo**: lobby → selección de personaje y kart → selección de pista → carrera.
- **Selección de personaje y kart** (`select_card.gd`): cada jugador tiene una tarjeta con su retrato (arte de `assets/art/characters`), la vista 3D del kart con su conductor, la tira de los 22 personajes y la de los 6 vehículos (con su arte, la opción actual resaltada), las estadísticas en barras (verde mejor, rojo peor) y la sinergia. Con 3-4 jugadores la tarjeta es compacta y con 5-8 mínima.
- **Selección de pista** (`track_select.gd`): cuadrícula con los mapas de las 10 pistas (recortados de la imagen de diseños), ficha con nombre, descripción, largo, ambiente y vueltas (LB/RB o -/+). Cualquier jugador mueve; A/Enter arranca. En la sala en línea el anfitrión elige con T y se ve el mapa.
- **Arte**: `ArtLibrary` carga `assets/art/{characters,vehicles,tracks}/<id>.png`; si falta un archivo se usa el modelo 3D / un cuadro de color. Herramientas: `tools/crop_roster_art.gd`, `tools/crop_track_art.gd`. Lista de lo dibujado: `docs/ART_PROMPTS.md`. Imágenes © DCRSoft, derechos reservados.
- **Memoria de la sesión** (`GameSession.memory`, se conserva entre carreras y al pasar por el menú): el lobby recupera a los jugadores activos con su kart, equipos, bots, vueltas y pista (los mandos desconectados se omiten); la selección recuerda el personaje de cada dispositivo y el vehículo de cada kart; la sala en línea recuerda tu elección.
- **Arranque de la cuenta atrás**: se arranca con la cuenta de 3 s. Acelerar con **más de 2 s** por delante **ahoga el motor** (2 s sin poder avanzar, "¡MOTOR AHOGADO!"); acelerar justo a los **2 s** da el turbo máximo ("¡ARRANQUE TURBO!") y, si se acelera después, el turbo baja de forma proporcional hasta 0 en el momento de la salida. Solo cuenta para humanos locales (no IA ni marionetas). Efectos `launch_boost` y `stalled` en `data/effects`.
- **Minimapa**: cada vista dibuja abajo a la derecha el trazado, la meta y un punto por kart (el propio destacado, con el color de equipo).

## Elementos del trazado (puentes, túneles, rampas y turbos)
- Cada pista lleva en `TrackData.features` sus elementos (posición como fracción de la vuelta): **zonas de turbo** (3+ por pista; el kart que pasa recibe el efecto `boost`), **rampas** (colisión real, saltan), **túneles** (techo y portales) y **puentes** (tablero y pilares de color propio, cañón de ~10 m en el terreno y agua / lava / vacío debajo).
- Se colocan por coordenadas en `tools/generate_tracks.gd` (`FEATURES`; los trazados y elementos salen de `tools/_trace/bake.py` a partir de los mapas). Código: `scripts/race/circuit_features.gd`, cañón y agua en `scenery.gd`.
- **Atajos (rutas alternas)**: cada pista tiene uno, ~80 m más corto que el tramo que salta. Sale de la carretera por el lado interior (hueco en el muro) y vuelve a ella; se ve como línea azul discontinua en el minimapa. `Circuit.progress_at()` mide el progreso por el atajo y lo traduce a la carretera principal (la vuelta cuenta igual); los bots deciden en cada pasada (60 %) si lo toman. Los trazados salen de `tools/_trace/shortcuts.py` (curva Hermite con ahorro 40-130 m, radio >= 18 m y separación mínima de la carretera) y se guardan en `TrackData.shortcuts`.

## Música y sonido
- **Música procedural propia** (sin recursos de terceros): `scripts/audio/music_composer.gd` compone un bucle de 12 compases por estilo (tempo, escala, progresión, bajo, acordes, arpegio, melodía con motivo y variación, batería) y `tools/generate_music.gd` lo renderiza a `assets/audio/music/<tema>.wav` (9 temas de pista + `menu` + fanfarria `resultados`, ~25 s cada bucle). Cada tema tiene su carácter: costa (reggae suave), neón (synthwave), bosque (folk), circuito (rock veloz), volcán (pesado), desierto (frigio), industrial (mecánico), nieve (campanas), fantasía (lidio brillante). **Se puede sustituir por música real** con el mismo nombre (.wav u .ogg).
- **Cuándo suena**: música de menú en el menú, el lobby y las selecciones; silencio en la cuenta atrás y entra la música de la pista con la salida; en la **última vuelta** sube de tono y tempo (con aviso); al terminar suena la fanfarria y vuelve la de menú; en la pausa baja de volumen. Volumen propio en Opciones (por defecto 40 %, y siempre por debajo de los efectos).
- **Efectos nuevos**: tic/confirmar/volver en los menús, turbo de zona, motor ahogado y aviso de última vuelta (más los que ya había).

## Pista flotante (Gran Premio Fantasía)
Tema `floating` (`ThemeData.floating`): sin terreno ni montañas; la carretera es un arcoíris que flota en el espacio sobre 6 plataformas circulares (disco, anillo luminoso, base de roca y cristales), con rocas flotantes, 4 planetas con anillos y ~700 estrellas. Caer fuera de la carretera hace reaparecer como siempre. Código en `scenery.gd` (`_build_floating`) y `circuit.gd` (colores arcoíris); modelos `float_rock` y `planet` en `prop_models.gd`.

## Gráficos: efectos, texturas, estilo cómic y atmósfera
Todo por código y escalado por calidad (`fx_level` y `textures` en `GraphicsSettings`: Baja = 0, Media = 1, Alta = 2):
- **Efectos de kart** (`scripts/kart/kart_fx.gd`, partículas de CPU): chispas del color del nivel de derrape y humo al derrapar, polvo / nieve de las ruedas con el color de la pista (`ThemeData.dust`), polvo de aterrizaje, llama del turbo y estallido al recibir un golpe. Los bots usan la mitad. En Baja solo las chispas (a 1/4).
- **Líneas de velocidad** en los bordes de la pantalla con velocidad alta y turbo (`speed_lines.gd`; Media y Alta).
- **Carretera**: marcas viales (línea central discontinua, amarilla en circuito e industrial, y bordes) en todas las calidades, y **grano de asfalto** triplanar (`texture_library.gd`); el terreno lleva motas de hierba/arena/nieve. Las texturas son procedurales (ruido sin costuras), sin descargas.
- **Karts y personajes** (`kart_materials.gd`): sombreado "cel" de bandas (Media y Alta) y **contorno de cómic** (Alta), con la normal suavizada guardada en `CUSTOM0` por `MeshBuilder.build(true)`.
- **Atmósfera**: capa de **nubes** que se desplaza (`ThemeData.cloud`, Media y Alta; no en la pista flotante), brillo (glow) más marcado en Alta y cámara con `near` de 0,15 para evitar parpadeos lejos.
- Capturas: `docs/art/carrera_*.png`; `race_shot.tscn -- --fx` fuerza chispas, humo y turbo para la captura.

## Bots y choques entre karts
- **Choques con peso** (`RaceManager._apply_kart_collisions`): cuando dos karts se acercan a menos de 1,55 m se empujan con un impulso de colisión parcialmente elástico repartido por **masa efectiva = peso^3** (el peso ya suma vehículo + conductor + artillero). Un kart pesado casi no cede y lanza al ligero; el ligero siempre influye algo en el pesado. Tras el choque baja el agarre lateral un instante (`bump_t`) para que el empujón no se corrija al momento, y suena un golpe. Probado: pesado→ligero (el ligero gana 11,5 m/s y el pesado pierde 4,4) y ligero→pesado (el ligero pierde 13,7 y el pesado gana 2,3).
- **Dificultad** (`BotProfile`): Fácil / Normal / **Difícil (por defecto)** / Experto. Se elige en el lobby (**D**), en la pantalla de pista (LT/RT o **D**) y la decide el anfitrión en línea (**D**); se recuerda en la sesión. Cambia habilidad, errores por minuto, derrapes, atajos, tiempo de reacción con ítems, ajuste dinámico, uso de zonas de turbo, línea ideal y atención a otros karts.
- **Conducción** (`bot_controller.gd`): línea interior en las curvas, **derrapes con mini turbo**, búsqueda de zonas de turbo y de cajas de ítems cuando no llevan ítem, rampas esquivadas en Fácil/Normal, adelantamientos y esquives a karts lentos, golpes laterales a quien tienen al lado (agresivos), **errores** (se desvían un rato), venganza contra quien los golpea y **ajuste dinámico** (si van muy por delante del mejor humano aflojan hasta un 10 %; si van muy por detrás aprietan hasta un 6 %, más fuerte en Fácil y casi nada en Experto).
- **Personalidades**: salen de los atributos del personaje (agresividad ← fuerza de golpe y peso, prudencia ← velocidad y peso, riesgo ← velocidad y derrape, torpeza ← manejo y derrape); los prudentes guardan los escudos hasta que hacen falta y los agresivos lanzan proyectiles aunque no haya objetivo claro.
- **Avisos en pantalla** (HUD): "X toma el atajo", "X te apunta con un misil", "X te embistió".
- Diagnóstico: `scenery_probe.tscn -- --diff=N [--only=pista]` corre 1 vuelta de IA por pista con ese nivel (tiempos: Fácil ~97 s, Normal ~85 s, Experto ~81 s en el Circuito Internacional).

## Selección con arte en todos los modos
La sala en línea usa ahora las mismas tarjetas con arte que el modo local: lista visual de la sala (retrato del conductor, vehículo y estado de cada equipo), tu kart con retratos, tiras de personajes y vehículos y estadísticas en barras (con segunda tarjeta para el artillero si son 2 en esta PC), y el **anfitrión elige la pista en un selector con los mapas** (`track_picker.gd`, tecla **T** o X). Captura: `docs/art/sala_en_linea.png`.

## Sala de preparación (lobby) y vista previa
- **Lobby con placas de metal** (`lobby.gd`, `lobby_card.gd`, `lobby_tile.gd`, `device_icon.gd`): logo, título "SALA DE PREPARACIÓN", aviso del siguiente paso, cuatro tarjetas de kart (color del kart o del equipo, icono de mando o teclado, nombre del dispositivo, rol y equipo; las libres piden unirse) y cuatro casillas de opciones: **BOTS** (cantidad y nivel; X / D cambia el nivel), **VUELTAS** (LT/RT), **FUEGO AMIGO** (Select / F) y **PARRILLA** (karts en pantalla y corredores totales). Captura: `docs/art/lobby.png`.
- La vista previa 3D de personajes y karts (selección, sala en línea) **empieza de frente** y gira desde ahí.

## Estilo de los menús (placas de metal y fondo de escenario)
- **`UiKit`** (`scripts/ui/ui_kit.gd`) genera por código las placas de acero cepillado con biselado y remaches (9-slice tintable), los elementos de menú (normal / seleccionado en naranja) y un **tema global** que se instala en la ventana raíz (Button, PanelContainer y Label con contorno y sombra). `UiKit.draw_plate` y `chamfer` dan las placas de esquinas cortadas de los widgets dibujados a mano (tarjetas y casillas del lobby).
- **`MenuBackground`** (`menu_background.gd`): fondo de garaje oscuro con focos, columnas, vigas, malla metálica, suelo con resplandor, franja de peligro, chispas que suben y marco de placas con remaches. **Si existe `assets/ui/bg_menu.png` se usa esa imagen** en su lugar (arte propio, p. ej. un fondo generado a partir de tu portada).
- Aplicado a: menú principal (con el logo de la portada), lobby, selección de personajes, selección de pista, sala en línea, opciones, pausa y resultados. Capturas en `docs/art/` (`menu_principal.png`, `lobby.png`, `seleccion.png`, `seleccion_pistas.png`).

## Perfiles de jugador

Cada jugador puede crear su alias: en el lobby, con el jugador ya unido, pulsa A / Espacio (o P en la sala en línea) para elegir, crear o borrar un perfil (Y / Supr borra). El alias se escribe con el teclado o con el mando (rejilla de letras). Se ve en la tarjeta del lobby, la tabla de posiciones, los resultados y la sala en línea, y cada perfil guarda sus carreras, victorias, puntos y mejor tiempo por pista en `user://profiles.json` (solo en esa PC).

## Obstáculos y zonas especiales (pistas 11 en adelante)

Las pistas pueden traer obstáculos fijos (rocas, barriles, columnas, cristales: frenan y rebotan), móviles (vagonetas y engranajes giratorios) y peligrosos (barreras láser y respiraderos intermitentes: hacen trompo). Estrella, fantasma y gigante los atraviesan y los bots los esquivan según su nivel. Hay zonas de agua y cintas (empujan), hielo, viento, tóxico, baja gravedad y oscuridad. Primera tanda: Minas de Cuarzo, Templo de los Engranajes, Cañón del Reactor y Acueducto Titán.

## Copas y marcadores

Tras elegir personajes, en la pantalla de pista se alterna con Y / X / Select (o subiendo a las pestañas), C o Tab entre **carrera libre** y **copa**. Hay 8 copas (Chispa, Pistón, Nitro, Titán, Vórtice, Trueno, Apocalipsis y Leyenda), de 4 pistas seguidas, con los mismos bots y equipos y puntos 15, 12, 10, 8, 6, 4, 3, 2. Tras cada carrera se ve la clasificación (personas y equipos) y al final el campeón. Con 2 o más personas, o jugando por equipos, además se lleva un marcador de la sesión que se borra al cerrar el juego. Los perfiles guardan copas ganadas, victorias por equipo y por pista, y personaje y kart usados. 

Pistas nuevas 15 y 16: Alcantarillas Tóxicas y Bastión Tenebroso.

## Premiación y estadísticas

Al acabar la cuarta carrera de una copa hay una premiación animada: podio 3D con los karts ganadores (o los equipos), trofeo, confeti y fuegos artificiales. En el menú principal, **Estadísticas** muestra por perfil las carreras, victorias, podios, puntos, victorias en equipo, copas ganadas, personaje y kart más usados y el mejor tiempo y victorias de cada pista. Al cruzar la meta, el cronómetro de tu vista se detiene en tu tiempo final.

Pistas 17 a 20: Laboratorio Orbital (gravedad baja, portales y láseres), Autopista Antigravedad 8 (un ocho con un tramo sobre otro), Mansión Retorcida (oscuridad y fantasmas que ralentizan) y Parque Acuático (corrientes y flotadores).

## Las 32 pistas

21 a 32: Garganta Musical, Descenso Alpino, Catacumbas de Arena, Ruta Celeste, Castillo Mecánico, Autopista Transcontinental, Metrópolis Vertical, Archipiélago Volcánico, **Escape TurboBros**, Sabana Salvaje, Megafábrica Automotriz y Senda Arcoíris: El Colapso.

**Escape TurboBros** (29) no es un circuito: se corre una sola vez de la ciudad A a la ciudad B por un yermo, con chatarra, vehículos que cruzan, meteoros y tres rutas alternas más cortas pero con obstáculos. El HUD muestra el porcentaje recorrido.

## Misil nuclear, cielo peligroso y Escape TurboBros

**Misil nuclear** (ítem raro, nunca para los dos primeros): busca al líder; solo lo detiene el Escudo o escapar activando el Cohete cuando ya está cerca. Su explosión alcanza un radio del 60 % del ancho de la pista. En la **32** caen meteoritos. **Escape TurboBros** mide unos 5,9 km, con tres puentes alternos que acaban en salto y mercenarios que disparan misiles cerca de la meta. Los impactos del cielo se marcan en el suelo antes de caer.

## Eliminación y modos en línea

**Eliminación:** al completar cada vuelta quedan fuera los últimos (2 si corren 6 o más, 1 si corren 5 o menos) y gana quien sobreviva; las vueltas salen del número de corredores. Salen más ataques y trampas, y los primeros puestos reciben un 50 % más de escudos. No se juega en recorridos de A a B. Quien cae pasa a ver al líder.

**En línea:** el anfitrión elige el modo (tecla M, o Y dentro del selector de pista): carrera libre, copa (empieza en la primera pista de la copa elegida; el anfitrión pasa a la siguiente carrera) o eliminación. Prueba de red por modo: `powershell -File tools/net_test.ps1 -Mode 0|1|2`.

## Android (pruebas)

`powershell -File tools/export_android.ps1` genera `F:\Dev\TurboBros-v0.1.0-android.apk` (arm64 y armeabi-v7a, paquete `com.dcrsoft.turbobros`, firmado con una llave de depuración que se crea fuera del repositorio). Requiere las plantillas de Android de Godot 4.7.2 y JDK 17 en `F:\Dev\Tools`, y el SDK de Android. Se juega con la pantalla táctil o con mando (ver `docs/ANDROID.md`); arranca en calidad Baja.

