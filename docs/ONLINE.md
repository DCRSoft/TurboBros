# Multijugador en línea

Usa el **multijugador de alto nivel de Godot sobre ENet** (`ENetMultiplayerPeer`, UDP, puerto **24680** por defecto).

## Por el servidor de salas (recomendado por Internet)
Nadie tiene que abrir puertos: todos se conectan a un servidor que reparte **códigos de sala** y reenvía los mensajes
(no simula la carrera ni guarda datos de los jugadores).

1. La dirección puede venir **ya puesta y oculta**: una línea (`nombre` o `nombre:puerto`) en `servidor.local.txt`
   en la raíz del proyecto (se incluye en el build) o en `servidor.txt` junto a `TurboBros.exe` (tiene prioridad).
   Ninguno se sube al repositorio. Sin ellos, el menú muestra **Servidor** para escribirla (se recuerda).
2. Quien organiza elige **Crear sala en el servidor** (◀ ▶: visible en la lista o solo con código).
3. Los demás entran en **Buscar partidas** (se ve el creador, el modo, los equipos y la fase) o escriben el código.

### Poner en marcha el servidor
La carpeta `server/` funciona sola (no necesita el resto del proyecto):

```powershell
F:\Dev\Tools\Godot\Godot_v4.7.2-stable_win64_console.exe --headless --script server/relay_server.gd -- --port=24680
```

En un servidor Linux se instala como servicio ([server/turbobros-salas.service](../server/turbobros-salas.service)):
Godot en `/opt/turbobros/godot`, la carpeta en `/opt/turbobros/server`, un usuario `turbobros` sin privilegios y
`systemctl enable --now turbobros-salas`. Así arranca solo al reiniciar el servidor y se levanta si se cae.

Límites: 40 salas, 12 equipos por sala, 24 conexiones por dirección, tope de tráfico por conexión y corte tras 6
códigos equivocados. El tráfico **no va cifrado**.

Los equipos solo juegan juntos si tienen la **misma versión** del juego.

## Cómo se juega (directo)
1. Menú principal → **En línea**.
2. Un jugador elige **Crear partida** (anfitrión). La sala muestra su IP local.
3. Los demás eligen **Unirse a una partida**, escriben la IP del anfitrión (hace falta teclado) y pulsan Enter.
4. La sala avanza en **tres fases** que marca el anfitrión:
   1. **Sala (esperando jugadores):** el anfitrión elige el **tipo de partida** (modo, bots, dificultad, vueltas, fuego amigo) con ▲ ▼ ◀ ▶ y todos ven quién se ha conectado. **Start / Enter** continúa.
   2. **Personajes y karts:** cada PC elige personaje y kart y se marca **listo** (A). **Y** sube o baja un **acompañante** (un segundo personaje sin jugador; **LB/RB** lo cambian, `Z`/`X` en teclado). Un **segundo jugador** de la misma PC se sube como artillero pulsando **A** en su mando (B lo baja).
   3. **Pista:** con todos listos, el anfitrión elige pista o copa (los demás la ven) y da la salida con **A**; **B** vuelve a la fase anterior.
5. Al terminar, resultados y vuelta a la sala (fase 1) sin perder la conexión.

Reglas: **1 o 2 jugadores por PC, una sola vista**; hasta **12 karts** entre humanos y bots (los bots los simula el anfitrión).
Por Internet, el anfitrión debe abrir/redirigir el puerto **UDP 24680** en su router (o usar una VPN tipo Radmin/ZeroTier/Tailscale).

## Cómo funciona
- **Entradas separadas de la lógica**: el kart solo lee `KartControls` (`KartController`). En red **nunca viajan los mandos**, solo el estado.
- **Cada PC simula SUS karts** (física arcade igual que en local) y envía su estado ~20 veces por segundo (`NetSync` → `net_state`, no fiable y ordenado). Los demás karts son **marionetas** (`Kart.make_remote()`): esfera cinemática que se interpola/extrapola hacia el último estado, sin física propia.
- **El anfitrión** gestiona la sala, la especificación de la carrera (`NetSession.build_spec`, determinista), la salida sincronizada (todos cargan → `net_begin` → cuenta atrás), las **llegadas** y los **resultados**. Los clientes calculan el progreso de todos para el HUD y la clasificación en vivo.
- **Ataques**: cada uso de ítem se replica como evento (`net_item_used`) y **todas las PCs lo ejecutan**, pero cada una **solo modifica sus propios karts**: la víctima aplica el efecto en su máquina (escudo, guardias y reflejo se resuelven allí). Proyectiles y trampas llevan un id común (`kart.net_id * 1000 + nº de uso`); si la víctima los destruye, avisa a las demás (`net_object_dead`). Los golpes cuerpo a cuerpo viajan como `net_melee` al dueño de la víctima.
- **Desconexión**: si un equipo se cae, su kart sale de la carrera; si cae el anfitrión, los clientes vuelven al menú.

## Limitaciones conocidas (versión inicial)
- Cada PC es autoritativa sobre su kart: sirve para jugar entre amigos, **no** está protegido contra trampas.
- Sin equipos en línea (todos contra todos) y sin descubrimiento automático de partidas en la red local (se escribe la IP).
- Las colisiones entre karts de distintas PCs son aproximadas (la marioneta no reacciona al choque, el dueño sí).
- Las cajas de ítems se recogen y reaparecen de forma independiente en cada PC.

## Pruebas
- Unitarias (especificación, marioneta): `selftest.tscn`.
- **Dos procesos reales en localhost** (sala → carrera completa → resultados idénticos en ambos):
```powershell
powershell -File tools/net_test.ps1
```
