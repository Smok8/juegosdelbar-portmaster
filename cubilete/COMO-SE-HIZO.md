# Cubilete — cómo se ha hecho

Juego propio de Smok para PortMaster, inspirado en el estilo de las
apps de mesa de HeyPuter que ya tenemos en el taller (ajedrez,
solitario, damas y cuatro en raya): interfaz nativa en español a
640×480, todo con mando, sin assets externos. No es un port de
HeyPuter (no tienen cubilete); el motor, la IA y la interfaz son
código nuevo.

Comprobado antes de empezar: no hay ningún cubilete ni dados de
póker en PortMaster (buscado por cubilete/poker dice/dice poker en
el catálogo; rebuscar en la app antes de publicar).

## Reglas elegidas

No hay un reglamento único del cubilete, así que la v1 usa la forma
clásica de bar en España, documentada en la guía:

- Cinco dados con caras As, K, Q, J, roja (10) y negra (9), de
  mayor a menor en ese orden.
- Hasta tres tiradas por turno: tirar, apartar los que sirven,
  relanzar el resto, y plantarse cuando convenga.
- Jugadas de mayor a menor: repóker, póker, full, escalera, trío,
  doble pareja, pareja y nada. El full gana a la escalera, como en
  el póker de cartas. Solo hay dos escaleras: mayor (10 a As) y
  menor (9 a K).
- Desempates como en el póker: grupo que forma la jugada primero
  (en el full manda el trío; en la doble pareja, la pareja alta) y
  luego los dados sueltos de mayor a menor. Empate exacto: la ronda
  no suma para nadie.
- Partida a rondas ganadas (3, 5, 7 o 10), con quien abre rotando
  cada ronda. Sin dinero ni apuestas.
- No se usa la variante en la que quien abre marca el máximo de
  tiradas de la ronda al plantarse: cada jugador tiene siempre sus
  tres tiradas. Si se echa en falta, es candidata a opción
  en una v2.

## Mesa de 2 a 4 jugadores

- En la misma consola: cuatro asientos configurables como humano,
  IA o vacío, en cualquier mezcla con al menos dos ocupados y un
  humano. Los humanos se pasan la consola.
- LAN hasta 4 consolas: una crea la mesa, las demás se unen, y el
  anfitrión puede añadir IA de relleno hasta completar cuatro antes
  de empezar.

## Estructura

- `game/engine.lua` — motor puro sin LÖVE: evaluación de jugadas
  con desempates y puntuación comparable, tiradas y la IA.
- `game/lan.lua` — protocolo LAN, mismo patrón que ajedrez/damas/
  cuatro en raya, ampliado a mesa de cuatro con anfitrión de relé.
- `game/main.lua` — interfaz: menú con vista previa, mesa con
  animación de cubilete y dados, marcador por asientos, pausa,
  temas de tapete y de dados.
- `game/conf.lua` — ventana 640×480, identidad `cubilete`.

## IA: enumeración exacta

La máquina decide qué dados apartar calculando el valor esperado de
cada subconjunto apartable. Solo hay 252 manos distintas como
multiconjunto de cinco dados, así que el motor memoriza la
evaluación de cada mano, la distribución de resultados al relanzar
desde cada subconjunto apartado y el valor óptimo por mano,
tiradas restantes y jugada a batir.

- El objetivo no es solo "la mejor jugada media": si ya hay una
  jugada cerrada a batir en la ronda, la IA maximiza la
  probabilidad de superarla (empatar vale medio punto). Por eso se
  planta en cuanto ya va ganando y arriesga cuando va por detrás.
- Sin jugada a batir, usa una utilidad que aproxima el percentil de
  cada jugada entre todas las tiradas posibles.
- Niveles: Fácil es heurística de bar (aparta el grupo mayor o los
  As/K sueltos, con despistes y plantadas tempranas); Medio mira un
  relanzamiento exacto con un poco de ruido; Difícil mira
  recursivamente todas las opciones hasta agotar el turno.
- En simulación de 300 rondas con semilla fija, Difícil ganó a
  Fácil 215 a 84 con 1 empate. La primera decisión difícil tarda
  unos 60 ms en el Oracle y las siguientes en torno a 1 ms, con las
  cachés calientes.

## Animación y sonido

Al tirar, el cubilete se agita sobre la mesa y se levanta mientras
los dados no apartados ruedan: rebotan, giran y cambian de cara
hasta asentarse en el resultado ya sorteado. Los apartados se
quedan quietos y marcados. El sonido es sintetizado: traqueteo del
cubilete, clacs de dados rodando con tono variable y golpe seco al
asentarse, además de clics de menú, apartar, plantarse y ganar.

## LAN

Mismo patrón que los juegos de mesa anteriores, con el anfitrión de
relé para hasta tres invitados:

- Descubrimiento por broadcast UDP (puerto 24265) con número de
  humanos en la mesa, e IP manual guardada si no aparece, que en
  Knulli ya nos pasó con el ajedrez.
- Sala de espera: el anfitrión ve cuántos humanos hay, ajusta la IA
  de relleno con L/R y empieza con A cuando la mesa está lista.
  Los invitados ven humanos, IA y rondas pactadas.
- Partida TCP por líneas (puerto 24264): `HELLO`, `LOBBY`, `START`
  con asiento propio y tipos de asiento, `ROLL` con dados y
  apartados de cada tirada, `STAND` con la jugada cerrada, `NEXT`
  para la siguiente ronda o revancha y `RESIGN`.
- Cada lado valida turno, número de tirada, que los dados apartados
  no cambien entre tiradas y que la jugada cerrada coincida con la
  última tirada antes de aplicar nada. El anfitrión comprueba que
  cada mensaje viene del asiento que dice ser y reenvía al resto.
- La IA de relleno la mueve el anfitrión y sus tiradas viajan como
  las de cualquier jugador.
- Retirarse deja al jugador fuera y la partida sigue entre los
  demás; si solo queda uno, gana. Una desconexión en partida cuenta
  como retirada. La siguiente ronda empieza cuando todos los
  humanos pulsan A.
- La IP propia se detecta con el truco de la ruta por defecto
  (nunca se anuncia 127.x, la lección de Zandronum).

## Controles

Una sola fuente: índices raw del mando H700 ya probados en los
juegos de HeyPuter (A=4, B=5, Y=6, X=7, L1=8, R1=9, Select=10,
Start=11), cruceta/stick con repetición. A tira la primera vez y
aparta/suelta el dado elegido, X vuelve a tirar, Y se planta, L1
pide pista en local (la IA difícil te marca qué apartaría), B/Start
pausa y Select+Start sale. El log anota cada botón raw y el estado.

## Guardado

En la carpeta de datos de LÖVE (`cubilete/conf` en la consola):
`ajustes.txt` (asientos, nivel, rondas, IA de relleno LAN, IP,
temas, sonido), `marcador.txt` (rondas ganadas por asiento,
empates y partidas) y `partida.txt` (mesa local a medias con
asientos, marcador, ronda, turno, dados, apartados y jugadas
cerradas, para Continuar).

## Pruebas

- `tests.lua` (Lua puro): categorías, jerarquía completa,
  desempates, tirada con apartados, IA (persigue el repóker, se
  planta si ya gana, busca la escalera cuando hace falta), la
  simulación Difícil contra Fácil y el protocolo LAN. Todo PASS.
- `harness.lua` (mando falso con los índices raw reales, capturas):
  menú, mesa de 4 mezclando humano/IA/humano/IA, temas y
  persistencia, repóker apartando tres ases, rondas completas con
  rotación de quien abre, pausa y guardar/continuar. Todo PASS.
- `harness-lan.lua` (cuatro asientos en localhost: anfitrión, dos
  invitados y una IA de relleno): sala, inicio, rondas validadas en
  todos los lados, siguiente ronda con todos listos y retirada de
  un invitado. Todo PASS.
- El harness prueba la lógica y las transiciones; los rótulos
  físicos, el audio en Knulli y el descubrimiento UDP entre
  consolas de verdad quedan para hardware.

Fallo cazado en el taller: con LÖVE 11.3/LuaJIT ARM del Oracle, el
juego caía con segfault en plena partida (pila corrupta en el hilo
principal, sin relación con una función concreta: caía igual sin
dibujar la mesa, sin sonido y sin rotación). Con el JIT desactivado
(`jit.off()` al arrancar) el harness completo pasa y el rendimiento
sobra para este juego, así que la v1 sale sin JIT por seguridad.

## Paquete

Zip PortMaster con lanzador `Cubilete.sh` (runtime love_11.5 de
PortMaster, sin empaquetar el motor), carpeta `cubilete/` con
`gamedata/`, portada y captura, `port.json` versión de esquema 4,
`gameinfo.xml` apuntando a la portada. Porter: Smok.
