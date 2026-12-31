# Diana electrónica — cómo se ha hecho

Séptimo juego de Juegos del bar, propio desde cero en LÖVE
(español, 640×480, sin assets externos), a petición de completar
la colección con la diana electrónica de máquina de bar.

## Revisión previa

- Modos de máquina revisados en manuales de dianas electrónicas
  (Count Down 301/501 con doble entrada/salida, Cricket y
  variantes, Count Up, Shanghai, Round the Clock, Killer, Golf,
  Gotcha…): se implementan los seis clásicos de bar: **301, 501,
  Cricket, Count Up (8 rondas), Shanghai (7 rondas) y Reloj**.
  Killer/Golf/Gotcha quedan como posibles ampliaciones.
- PortMaster: sin juego de dardos/diana encontrado en la web ni
  en el catálogo (rebuscar en la app antes de publicar).

## Diseño

- `game/engine.lua`: motor puro sin LÖVE. Orden estándar de
  sectores, geometría por radios relativos (bull 0.07/0.16,
  triple 0.53–0.62, doble 0.94–1.00), reglas de los seis modos
  (bust y salida a doble configurable, marcas/puntos de Cricket,
  Shanghai instantáneo, avance por multiplicador en Reloj),
  tabla de cierres 2–170 con búsqueda (bogeys incluidos) e IA
  de objetivo por modo. Estado serializable y `E.fromState`.
- `game/main.lua`: presentación estilo máquina (diana dibujada
  por sectores, marcador LED lateral, temas), mecánica de tiro,
  IA con dispersión por nivel y agrupación en difícil, sonido
  sintetizado, ajustes/marcador/partida guardada (serialización
  propia del estado del motor), pausa y estadísticas.
- `game/lan.lua`: LAN hasta 4, patrón de la colección
  (descubrimiento UDP 24287 + TCP 24286 por líneas, anfitrión
  relé que valida asiento/turno/dardo y recalcula el impacto
  desde las coordenadas; IA de relleno; abandono con relevo IA;
  revancha cuando todos pulsan A).

## Mecánica de tiro (analógicos)

- Stick izquierdo mueve la mira; la mira tiene **pulso**: un
  balanceo senoidal cuya amplitud crece con el tiempo apuntando
  (brazo cansado) y al cargar potencia.
- Lanzamiento por **gesto del stick derecho** (abajo arma,
  arriba suelta; la velocidad del empujón es la potencia y la
  desviación lateral del stick desvía el dardo) o manteniendo
  **A** con barra de potencia y zona verde (58–82).
- Impacto = mira con pulso en el instante de soltar +
  dispersión gaussiana según error de potencia y pulso; flojo
  cae bajo y por debajo de 24 rebota sin puntuar; pasado de 96
  puede rebotar en el aro. Animación de vuelo con escala,
  dardos clavados hasta fin de turno, partículas y sonidos de
  vuelo/impacto/rebote/¡180!

## Controles

Una sola fuente raw H700 probada en la colección:
A=4 B=5 Y=6 X=7 L1=8 R1=9 Select=10 Start=11; ejes 1/2 stick
izquierdo y 3/4 derecho (a confirmar en hardware). X pide la
pista de cierre (tabla del motor) u objetivo del modo.

## Pruebas

- `tests.lua` (Lua puro): 140 PASS — geometría y bordes,
  las 60 casillas, reglas de los seis modos, bust/salida a
  doble, cierres 2–170 y bogeys, Cricket con puntos, Shanghai
  instantáneo, Reloj, objetivos IA y estado serializable.
- `harness.lua`: mando falso raw H700 + ejes sobre LÖVE 11.5 +
  Xvfb: menú, tema y persistencia, partida Count Up completa
  contra IA, gesto de stick derecho, barra de potencia, pista,
  pausa, guardar/continuar. ALL PASS; capturas revisadas.
  Fallos cazados: serialización con claves numéricas (el
  delimitador de número no incluía `=`) y dispersión demasiado
  fina (IA media a 160/turno; recalibrada por nivel).
- `harness-lan.lua`: anfitrión + invitado en localhost, partida
  Count Up completa validada en ambos lados. ALL PASS en los
  dos procesos.

## Paquete

`diana-portmaster-v1.zip`: lanzador `Diana.sh` (runtime
love_11.5 de PortMaster), `port.json` esquema 4, `gameinfo.xml`
con portada propia, captura in-game distinta, README y guía.
Porter Smok; sin nombre real dentro ni en el nombre.

## Corrección del marcador (v1, sin publicar aún)

Al probar en la consola, las marcas de Cricket en una sola línea
no cabían en el panel lateral y se cortaban los últimos números.
Se revisaron los seis modos con 1-4 jugadores y puntuaciones
exigentes (`harness-panel.lua`, 24 capturas en `shots-panel/`):
marcas de Cricket en rejilla 4+3 con X verde al cerrar, nombre
que se acorta a J1 cuando la puntuación es larga (antes pisaba
los números), «21/21» de Reloj que se partía en dos líneas y
pista que se salía por abajo del panel. Regresión tras el arreglo:
motor 140 PASS, mando falso partida completa PASS y LAN
anfitrión+invitado PASS. Se mantiene la v1 al no estar
publicada todavía.

## Pendiente de hardware

Rótulos físicos, ejes analógicos reales (orden y signo del
stick derecho para el gesto), sensación de pulso/potencia,
audio en Knulli, descubrimiento LAN entre consolas reales (si
falla, IP a mano) y ROCKNIX. Sin publicar hasta el visto bueno
en la RG40XX H.
