# Cuatro en raya — cómo se ha hecho

Juego propio de Smok para PortMaster, inspirado en el estilo de las
apps de mesa de HeyPuter que ya tenemos en el taller (ajedrez,
solitario y damas): interfaz nativa en español a 640×480, todo con
mando, sin assets externos. No es un port de HeyPuter (no tienen
cuatro en raya); el motor, la IA y la interfaz son código nuevo.

Comprobado antes de empezar: no hay ningún cuatro en raya en
PortMaster (revisado el árbol de PortMaster-New por connect/cuatro/
four/raya/gravitrips; rebuscar en la app antes de publicar).

## Estructura

- `game/engine.lua` — motor puro sin LÖVE: tablero 7×6, gravedad,
  detección de victoria en 4 direcciones con la línea ganadora,
  deshacer, serializar la partida como columnas ("4435…") e IA.
- `game/lan.lua` — protocolo LAN, mismo patrón que ajedrez/damas.
- `game/main.lua` — interfaz: menú con vista previa, partida con
  animación de caída, panel con marcador y relojes, pausa, temas.
- `game/conf.lua` — ventana 640×480, identidad `cuatro-en-raya`.

## IA: minimax con poda alfa-beta

Minimax es mirar jugadas por delante: la máquina prueba cada
columna, imagina la mejor respuesta del rival, la suya, etc., y se
queda con la columna que mejor sale suponiendo que el rival también
juega bien. La poda alfa-beta descarta ramas que ya no pueden
mejorar el resultado, para poder mirar más lejos en el mismo tiempo.

- Evaluación: ventanas de 4 casillas (2/3 fichas propias sin rival
  suman, las del rival restan un poco más para que bloquee) y bonus
  por fichas cerca del centro.
- Orden de columnas centro-primero para podar mejor.
- Niveles: Fácil profundidad 2 con despistes (45 % de jugada al
  azar), Medio profundidad 4 con algún despiste (12 %), Difícil
  profundidad 6 y Experto profundidad 8, sin despistes.
- Ganar en el acto lo hace siempre, incluso en Fácil.
- Tiempos medidos con LuaJIT en la máquina de desarrollo: Experto
  0,58 s en la apertura y 1,22 s en medio juego. En la H700 será
  más lento; pendiente de confirmar en hardware si Experto se hace
  pesado (si lo es, bajar a profundidad 7 en una v2).

## LAN

Mismo patrón que el ajedrez y las damas de HeyPuter:

- Descubrimiento por broadcast UDP (puerto 24255) e IP manual
  guardada si no aparece, que en Knulli ya nos pasó con el ajedrez.
- Partida TCP por líneas (puerto 24254): `HELLO`, `START` con
  color/reloj/quién sale, `MOVE columna relojR relojY`, `RESIGN`,
  `DRAW`/`DRAWACCEPT`/`DRAWDECLINE`, `REMATCH` y `END`.
- Cada lado valida la jugada recibida con su propio motor (turno y
  columna no llena) antes de aplicarla; si no cuadra, corta.
- Revancha con colores cambiados y sale el otro.
- La IP propia se detecta con el truco de la ruta por defecto
  (nunca se anuncia 127.x, la lección de Zandronum).

## Controles

Una sola fuente: índices raw del mando H700 ya probados en los
juegos de HeyPuter (A=4, B=5, Y=6, X=7, L1=8, R1=9, Select=10,
Start=11), cruceta/stick con repetición. A confirma/suelta, B
pausa/atrás, X deshacer, Y pista (no en LAN), Start pausa,
Select+Start salir. El log anota cada botón raw y el estado.

## Guardado

En la carpeta de datos de LÖVE (`cuatroenraya/conf` en la consola):
`ajustes.txt` (color, nivel, reloj, IP, temas, sonido),
`marcador.txt` (victorias/tablas) y `partida.txt` (partida local a
medias para Continuar). Ojo con un fallo cazado en las pruebas: el
patrón de lectura de ajustes heredado usaba `[^%n%r]`, que en Lua
excluye las letras n y r, no los saltos de línea; corregido a
`[^\n\r]`. Revisar si afecta a ajedrez/damas (valores sin n/r
casi siempre, por eso no se notó).

## Pruebas

- `tests.lua` (Lua puro): 30 comprobaciones — gravedad, victorias
  en 4 direcciones, empate a tablero lleno, deshacer, serializar,
  IA gana/bloquea/centro, partida completa Difícil contra Fácil
  (Difícil no pierde) y protocolo LAN. Todo PASS.
- `harness.lua` (mando falso con los índices raw reales, capturas):
  menú, temas y persistencia, reloj, nivel, partida contra la IA,
  pista, deshacer, pausa, guardar/continuar, 2 jugadores con
  victoria vertical, marcador y revancha. Todo PASS.
- `harness-lan.lua` (dos instancias en localhost): crear/unirse por
  IP manual, jugadas en ambos sentidos validadas, rendición y
  revancha con colores cambiados. Todo PASS en host y guest.
- El harness prueba la lógica y las transiciones; los rótulos
  físicos, el audio en Knulli, el descubrimiento UDP entre dos
  consolas y el tiempo de Experto en la H700 quedan para hardware.

## Paquete

Zip PortMaster con lanzador `CuatroEnRaya.sh` (runtime love_11.5 de
PortMaster, sin empaquetar el motor), carpeta `cuatroenraya/` con
`gamedata/`, portada y captura, `port.json` versión de esquema 4,
`gameinfo.xml` apuntando a la portada. Porter: Smok.
