# Los chinos — cómo se ha hecho

Juego propio de Smok para PortMaster, en el estilo de Juegos del
bar (cuatro en raya, cubilete y dominó): interfaz nativa en
español a 640×480, todo con mando, sin assets externos. Motor, IA
e interfaz son código nuevo en LÖVE.

Comprobado antes de empezar: no aparece ningún juego de los chinos
en PortMaster (buscado por chinos/coins/morra en el catálogo web;
rebuscar en la app antes de publicar).

## Reglas elegidas

El juego de los chinos es el de las monedas en el puño de los bares
de España. En algunas zonas se juega a dos y a 2 o 5 manos;
la v1 lo deja así por defecto y lo amplía a mesa de 2 a 4:

- Cada jugador esconde **0..3 monedas** en secreto.
- Se canta por turnos el **total** entre todos los puños, **sin
  repetir número**. Abre un jugador y la apertura rota cada mano.
- **Gana la mano quien acierta el total exacto**; si nadie acierta,
  la mano no suma.
- Partidas **a 2 manos**, **a 5 manos** o a **retirar moneda**:
  quien gana una mano retira una de sus 3 monedas (y solo puede
  esconder las que le quedan); gana quien se queda sin monedas.

## Mesa de 2 a 4

- En la misma consola: asientos humano/IA/vacío en cualquier
  mezcla con al menos dos ocupados y un humano. Con más de un
  humano hay **pantalla de pase de consola** al esconder, para que
  nadie vea el puño ajeno.
- LAN hasta 4 consolas: una crea la mesa, las demás se unen y la
  IA rellena si el anfitrión quiere. Puños ocultos de verdad: cada
  invitado solo manda el suyo al anfitrión y nadie ve los demás
  hasta la revelación.

## Estructura

- `game/engine.lua` — motor puro sin LÖVE: reglas, orden de
  cantada, ganador de mano, distribuciones de probabilidad por
  convolución, memoria de rivales y la IA.
- `game/lan.lua` — protocolo LAN, mismo patrón que el resto de
  Juegos del bar, con puños ocultos y anfitrión que valida.
- `game/main.lua` — interfaz: menú con vista previa, mesa con
  puños cerrados que se agitan y se abren con las monedas en la
  palma, burbujas de cantada, selector de monedas y de número con
  los ya cantados tachados, pase de consola, pausa, temas de
  tapete y de monedas, sonidos sintetizados con tintineo.
- `game/conf.lua` — ventana 640×480, identidad `chinos`.
- Sin JIT (`jit.off()`), como el resto de la colección de mesa.

## IA

Tres niveles, sin mirar puños ajenos:

- **Fácil**: esconde casi al azar y canta con mucho ruido.
- **Medio**: distribución previa del puño rival (centro más
  probable), convolución para el total de los demás y cantada casi
  siempre al total más probable libre; al esconder valora que el
  total caiga en zona cantable.
- **Difícil**: además **memoria por rival** —cuánto esconde cada
  uno y cuánto farolea al cantar respecto a su puño, con
  actualización bayesiana sencilla—, lee las cantadas previas para
  desplazar la distribución (quien canta muy alto probablemente
  esconde mucho) y farolea al esconder: si los rivales cantan alto
  esconde poco, y quien abre se permite extremos.

En simulación con semilla fija a 5 manos, la difícil ganó a la
fácil 188-112 y la media 191-109 en 300 partidas cada una. Contra
un rival que siempre esconde 3, la difícil lo aprende y canta el
total seguro 50 de 50 veces en la prueba.

## LAN

Mismo patrón que los juegos de mesa anteriores, con anfitrión de
relé para hasta tres invitados y manos ocultas:

- Descubrimiento por broadcast UDP (puerto 24285) e IP manual
  guardada si no aparece.
- Sala de espera: el anfitrión ve cuántos humanos hay, ajusta la
  IA de relleno con L/R y empieza con A cuando la mesa suma 2-4.
- Partida TCP por líneas (puerto 24284): `HELLO`, `LOBBY`,
  `START` con asiento propio y tipos de asiento, `HIDE` con el
  puño de cada invitado (solo al anfitrión), `HIDDEN` de aviso sin
  enseñar, `CALL` públicas validadas, `REVEAL` con todos los puños
  al cerrar la mano, `NEXT` y `RESIGN`.
- El anfitrión valida asiento, mano en curso, rango del puño y que
  la cantada sea de su turno y no repita número. El invitado no
  cierra la mano hasta recibir el `REVEAL`: nunca calcula con
  puños que no conoce.
- La IA de relleno la mueve el anfitrión. Si un invitado abandona
  o se desconecta, la IA lleva su puño y la partida sigue. Si se
  va el anfitrión, la mesa se cierra. La siguiente mano empieza
  cuando todos los humanos pulsan A.
- La IP propia se detecta con el truco de la ruta por defecto
  (nunca se anuncia 127.x).

## Controles

Una sola fuente: índices raw del mando H700 probados en el taller
(A=4, B=5, Y=6, X=7, L1=8, R1=9, Select=10, Start=11).

- Cruceta/stick: elegir monedas o número (salta los ya cantados).
- **A**: confirmar puño, cantar, seguir.
- **L1**: pista al cantar, solo en local.
- **B/Start**: pausa. **Select+Start**: salir.

## Pruebas

- `tests.lua` (Lua puro): reglas, orden de cantada, ganador,
  distribuciones, memoria, IA contra rival predecible,
  simulaciones difícil/media contra fácil, mesa de 4 sin cantadas
  repetidas y protocolo LAN. ALL PASS.
- `harness.lua`: mando falso con los índices raw H700 sobre
  LÖVE 11.5 + Xvfb en local, mesa humano/IA/humano/IA a 2 manos:
  menú, asientos, modo, temas y persistencia, pase de consola,
  esconder, cantadas, revelado con puños correctos, mano 2, pausa,
  guardar y continuar. Capturas revisadas; corregidos el selector
  que pisaba los puños y las monedas descentradas en la palma.
- `harness-lan.lua`: mesa LAN de 4 en localhost (anfitrión + dos
  invitados + IA de relleno): sala, puños ocultos, mano completa
  validada y revelada en los tres lados, mano 2 y retirada de un
  invitado con relevo por IA. ALL PASS en los tres procesos.
- Fallo cazado: el patrón Lua del `REVEAL` con `%-` dentro de la
  clase de caracteres no parseaba; corregido y con centinela -1
  para cantadas ausentes.

## Paquete

`chinos-portmaster-v1.zip`: lanzador `Chinos.sh` con el runtime
`love_11.5` de PortMaster (no se empaqueta el motor), carpeta
`chinos/` con `gamedata/` (conf/engine/lan/main), portada propia
y captura in-game distintas, README y guía. `port.json` con
versión de esquema 4, porter Smok, sin nombre real del porter
dentro ni en el nombre del zip. Validador de autoinstall del
taller en verde.

## Pendiente de hardware

Rótulos físicos en la RG40XX H, audio en Knulli, descubrimiento
LAN entre consolas reales (si falla, IP a mano como en el
ajedrez), sensación de la animación de puños y ROCKNIX. Sin
publicar hasta el visto bueno en hardware.
