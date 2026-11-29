# Voces de los personajes (grabaciones)

Si esta carpeta no tiene grabaciones, el juego usa voces **sintetizadas por código**. Cada archivo que pongas aquí
sustituye solo a esa frase; las que falten siguen sintetizadas.

## Dónde van

`assets/audio/voices/<personaje>/<tipo>_<1..3>.wav` (también `.ogg`).
Ejemplo: `assets/audio/voices/drancr/boost_1.wav`.

Personajes: `agnelopolus`, `bolizaur`, `brasa`, `chanekill`, `clarstar`, `drancr`, `elcris`, `elpetr`, `end`, `ferchaos`, `fungo`, `gloop`,
`grunk`, `hit0m1`, `huesos`, `illidan`, `kraki`, `ojon`, `polewar`, `tornillo`, `xyla`, `zorp`.

| Tipo | Cuándo suena |
|------|--------------|
| `hurt` | recibe un golpe |
| `taunt` | golpea a un rival |
| `boost` | usa un turbo o pasa por una zona de turbo |
| `crash` | choca contra un muro, un obstáculo u otro kart |
| `complain` | le afecta algo molesto (tinta, controles invertidos…), llega fuera del podio o queda eliminado |
| `cheer` | llega entre los tres primeros |

Si grabas en bruto (con silencio al principio, estéreo o a bajo volumen), prepáralas con:

```powershell
python tools/prepare_voices.py F:/Dev/TurboBros-voces/drancr drancr b
```

(carpeta de origen, personaje y sufijo de los nombres: `taunt_1b.wav` se guarda como `taunt_1.wav`).

Recomendado: frases cortas (menos de 1 s), mono, 22 050 o 44 100 Hz y con un volumen parecido entre sí.

Después de añadir o cambiar grabaciones hay que **volver a generar el build** (`tools/export_local.ps1`).
Solo suben al repositorio grabaciones propias o con permiso (ver `LICENSE-ASSETS.md` y `CREDITS.md`).

## Escuchar las voces sintetizadas

```powershell
F:\Dev\Tools\Godot\Godot_v4.7.2-stable_win64_console.exe --headless --path . --script tools/export_voices.gd -- F:/Dev/TurboBros-voces
```
