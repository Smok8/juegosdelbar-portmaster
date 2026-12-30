# Dominó por parejas — cómo se ha hecho

Juego propio de Smok para PortMaster, inspirado en el estilo de
las apps de mesa de HeyPuter que ya tenemos en el taller (ajedrez,
solitario, damas, cuatro en raya y cubilete): interfaz nativa en
español a 640×480, todo con mando, sin assets externos. No es un
port de HeyPuter (no tienen dominó); el motor, la IA y la
interfaz son código nuevo.

Comprobado antes de empezar: no aparece ningún dominó en
PortMaster (buscado por domino/dominoes en el catálogo web y en
el repo PortMaster-New; rebuscar en la app antes de publicar).

## Reglas elegidas

El dominó por parejas es el de bar de toda la vida en España, con
variantes por casa. La v1 usa esta forma clásica, documentada en
la guía:

- Juego **doble-seis de 28 fichas**, cuatro jugadores en dos
  parejas fijas (asientos 1+3 contra 2+4, compañero enfrente),
  **7 fichas por jugador y sin robo**: quien no puede poner,
  pasa.
- **Primera mano**: sale quien tiene el **doble seis** y está
  obligado a ponerlo. **Manos siguientes**: abre por turno el
  siguiente asiento, con la ficha que quiera. (En algunas casas
  abre quien ganó la mano anterior; queda como posible opción.)
- Los dobles van atravesados y no abren tercer extremo.
- La mano acaba por **dominó** (un jugador se queda sin fichas)
  o por **cierre/tranque**: cuatro pases seguidos. En el cierre
  gana la pareja con **menos puntos** en la mano; empate, nadie
  suma.
- La pareja ganadora se apunta **los puntos de las fichas que
  les quedan a los rivales** (no los del compañero; en el
  reglamento de federación cuentan todas las que quedan, otra
  variante posible). Partida a 50/100/200/300 puntos.

## Mesa de 4

- En la misma consola: los cuatro asientos se configuran como
  humano o IA en cualquier mezcla con al menos un humano. Por
  defecto tú eres el asiento 1 y la IA hace de compañero y de
  rivales. Si juega más de una persona hay **pantalla de pase de
  consola** entre turnos humanos para no enseñar la mano.
- LAN hasta 4 consolas: una crea la mesa, las demás se unen y la
  IA rellena hasta completar los cuatro asientos. Las manos son
  ocultas de verdad: cada invitado solo recibe la suya.

## Estructura

- `game/engine.lua` — motor puro sin LÖVE: mazo, reparto,
  jugadas legales, colocación orientada en la cadena, cierre,
  puntuación por parejas, serialización y la IA.
- `game/lan.lua` — protocolo LAN, mismo patrón que el resto de
  la colección de mesa, ampliado a manos ocultas con anfitrión
  que reparte y valida.
- `game/main.lua` — interfaz: menú con vista previa, mesa con la
  cadena en serpiente (10 fichas por fila, dobles atravesados,
  extremos marcados), mano propia abajo, fichas boca abajo de
  los demás, marcador por parejas con fallos conocidos, pausa,
  temas de tapete y de fichas, animación de la ficha que entra
  volando desde el asiento y aviso de pase.
- `game/conf.lua` — ventana 640×480, identidad `domino`.
- Sin JIT (`jit.off()`), como en el cubilete: en el taller,
  LÖVE 11.3/LuaJIT ARM caía con segfault en plena partida en
  otro juego de mesa; interpretado sobra y la IA difícil decide
  en torno a 0,08 s en el Oracle.

## IA

Tres niveles, todos sin mirar manos ajenas: solo mano propia,
cadena, cuentas de fichas y **fallos deducidos de los pases**
(si pasaste con extremos 4 y 5, no tienes cuatros ni cincos; el
marcador lo muestra para todos, como en la mesa de verdad).

- **Fácil**: heurística floja con despistes; a veces juega al
  azar y tiende a soltar la ficha gorda que encaja.
- **Medio**: heurística de mesa — soltar puntos, poder seguir
  jugando, diversidad de palos, no dejar dobles ahorcados,
  abrir por el palo fuerte, dejar extremos que el compañero
  probablemente tenga y los rivales no (probabilidad sin
  reemplazo con los fallos conocidos), oler el cierre si va
  ligero y no regalar el dominó al siguiente.
- **Difícil**: Monte Carlo con determinización. Imagina repartos
  de las fichas sin ver compatibles con los fallos conocidos
  (muestreo con backtracking, primero las fichas más
  restringidas), simula el resto de la mano con la política
  media para todos y promedia los puntos netos de cada jugada,
  con la heurística como prior. 40 muestras (72 si quedan pocas
  fichas sin ver). No es trampa: son manos posibles, no las
  reales.

En simulación con semilla fija, la pareja Media ganó a la Fácil
53 manos a 25 (2 empates), 1033 a 386 puntos en 80 manos. La
Difícil ganó a la Fácil 5 a 3 manos, 98 a 46 puntos en 8 manos
de prueba.

## LAN

Mismo patrón que los juegos de mesa anteriores, con el
anfitrión de relé para hasta tres invitados, pero con manos
ocultas:

- Descubrimiento por broadcast UDP (puerto 24275) e IP manual
  guardada si no aparece, que en Knulli ya nos pasó con el
  ajedrez.
- Sala de espera: el anfitrión ve cuántos humanos hay, ajusta la
  IA de relleno con L/R y empieza con A cuando la mesa suma
  cuatro.
- Partida TCP por líneas (puerto 24274): `HELLO`, `LOBBY`,
  `START` con asiento propio y tipos de asiento, `HAND` con la
  mano de cada invitado (solo la suya), `MOVE`/`PASS` de cada
  turno, `REVEAL` con todas las manos al terminar la mano,
  `NEXT` para la siguiente mano o revancha, `CONVERT` y
  `LEAVE`.
- El anfitrión conoce todas las manos porque reparte: valida
  que la ficha jugada está en la mano de quien la juega y que
  quien pasa de verdad no tiene jugada. Cada invitado valida
  turno, mano en curso y que la ficha encaja en el extremo
  antes de aplicarla. Una jugada inválida de un invitado pasa
  su asiento a la IA en vez de romper la mesa.
- La IA de relleno la mueve el anfitrión y sus jugadas viajan
  como las de cualquier jugador.
- Si un invitado abandona o se desconecta, la IA lleva su
  asiento y la partida sigue. Si se va el anfitrión, la mesa se
  cierra. La siguiente mano empieza cuando todos los humanos
  pulsan A; entonces el anfitrión reparte y manda a cada uno
  su mano.
- La IP propia se detecta con el truco de la ruta por defecto
  (nunca se anuncia 127.x, la lección de Zandronum).

## Controles

Una sola fuente: índices raw del mando H700 probados en el
taller (A=4, B=5, Y=6, X=7, L1=8, R1=9, Select=10, Start=11).

- Cruceta/stick: elegir ficha (las jugables en verde).
- **A**: poner; si encaja en los dos extremos, primero elige
  extremo y luego confirma. Sin jugada, A pasa.
- **X**: cambiar de extremo, o saltar a la siguiente jugable.
- **Y**: pasar (solo sin jugada). **L1**: pista en local.
- **B/Start**: pausa. **Select+Start**: salir.

## Pruebas

- `tests.lua` (Lua puro): mazo y reparto, salida forzada,
  jugadas legales y orientación de la cadena, cierre y
  puntuación por parejas con empate, serialización, IA
  (dominó, pase, salida por palo fuerte, muestreo que respeta
  fallos), simulaciones por parejas y protocolo LAN. ALL PASS
  en el Oracle con LuaJIT.
- `harness.lua`: mando falso con los índices raw H700 sobre
  LÖVE 11.3 + Xvfb en el Oracle, reparto fijado: menú, asientos
  humano/IA por parejas, temas, salida con doble seis, mano
  completa con pase de consola entre los dos humanos, mano
  siguiente con apertura rotada, pausa, guardar y continuar.
  Capturas revisadas.
- `harness-lan.lua`: mesa LAN de 4 en localhost (anfitrión +
  dos invitados + IA de relleno): sala, reparto con manos
  ocultas, mano completa validada en todos los lados, siguiente
  mano y abandono de un invitado con relevo por IA.

## Paquete

`domino-portmaster-v1.zip`: lanzador `Domino.sh` con el runtime
`love_11.5` de PortMaster (no se empaqueta el motor), carpeta
`domino/` con `gamedata/` (conf/engine/lan/main), portada propia
y captura in-game distintas, README y guía. `port.json` con
versión de esquema 4, porter Smok, sin nombres privados
dentro ni en el nombre del zip. Validador de autoinstall del
taller en verde.

## Pendiente de hardware

Rótulos físicos en la RG40XX H, audio en Knulli, descubrimiento
LAN entre consolas reales (si falla, IP a mano como en el
ajedrez), sensación de la animación y legibilidad de la cadena
con 28 fichas a 640×480, y ROCKNIX. Sin publicar hasta el visto
visto bueno en hardware.
