# Hundir los barcos — cómo se hizo

Juego propio desde cero en LÖVE, en el estilo de Juegos del bar:
español, 640×480, todo con mando y sin assets externos. Antes de
empezar se buscó en PortMaster por hundir la flota / battleship /
sea battle y no apareció ninguno (rebuscar en la app de la consola
antes de publicar, la búsqueda web no es exhaustiva).

## Reglas elegidas

- Flota clásica: portaaviones 5, acorazado 4, crucero 3,
  submarino 3 y patrullero 2 en tablero 10×10.
- Barcos en línea recta, sin tocarse ni en diagonal (forma
  europea/de papel; el juego comercial permite pegarlos).
- **Tocado repite turno** por defecto, como en papel en España;
  configurable en el menú a un disparo por turno. En LAN manda el
  ajuste del anfitrión.
- Colocación a mano con fantasma verde/rojo, giro con X,
  deshacer con B y flota al azar con Y para los que queden.

## Estructura

- `game/engine.lua` — motor puro sin LÖVE: colocación con regla
  de no tocarse, flota aleatoria, codificación de flota y
  disparos, resolución agua/tocado/hundido y la IA.
- `game/lan.lua` — protocolo LAN por líneas (abajo).
- `game/main.lua` — interfaz, animaciones, sonido sintetizado,
  guardado y red. Sin JIT, como el resto de la colección.
- `tests.lua`, `harness.lua`, `harness-lan.lua` — pruebas, no
  van en el zip.

## IA (sin trampas: solo conoce sus disparos)

- **Fácil**: caza al azar; con un tocado sin hundir, lo persigue
  solo el 55 % de las veces.
- **Medio**: caza en damero con paso igual al barco más pequeño
  que queda; en modo objetivo rodea tocados y prolonga líneas de
  dos o más con peso alto.
- **Difícil**: densidad de probabilidad. Superpone todas las
  colocaciones compatibles de cada barco que queda (sin aguas ni
  hundidos ni su perímetro, por la regla de no tocarse); si hay
  tocados sin hundir solo cuentan colocaciones que los cubran,
  con peso cuadrático por cobertura. Dispara a la casilla de
  mayor densidad.
- Medido en simulación (60 flotas aleatorias por nivel):
  fácil 70,4 disparos de media, medio 52,3, difícil 39,7.
- La **pista del almirante** (L1, solo local) usa el cálculo
  difícil con el conocimiento del jugador.

## LAN (2 consolas)

Patrón de la colección: descubrimiento broadcast UDP + IP manual
guardada; TCP por líneas con el anfitrión de árbitro
(puertos 24294/24295, magia `BARCOS1`).

- El invitado manda su flota solo al anfitrión (`FLEET`) para que
  valide disparos; el anfitrión nunca manda la suya, solo
  `RESULT` con agua/tocado/hundido y las casillas del hundido.
  El invitado jamás recibe el tablero rival (verificado en el
  harness: `placed[1] == 0` en el invitado).
- El anfitrión valida flota (decodificación estricta), turno,
  coordenadas y no repetir disparo.
- Revancha con `NEXT` en ambas consolas, alternando quién
  empieza; retirada con `RESIGN` o desconexión.

## Presentación y sonido (pulido)

- Mar con degradado y oleaje animado, tableros con coordenadas
  A-J/1-10, barrido de radar en aguas enemigas, cursor mira con
  pulso y coordenada en grande.
- Barcos dibujados por código: casco redondeado, proa, cubierta,
  torretas y puente en los grandes; fantasma de colocación que
  flota con balanceo.
- Disparo con proyectil en arco y estela, salpicadura con gotas
  al agua, explosión con humo al tocado, hundido con burbujas y
  el barco hundiéndose unos píxeles, confeti al ganar y banner
  de mensajes que entra deslizándose.
- Estado de flotas bajo cada tablero; la enemiga solo muestra
  hundidos conocidos, nunca tocados que no se conocen.
- 5 temas de mar y 4 estilos de barco persistentes.
- Sonido todo sintetizado: clic, colocación grave, giro,
  lanzamiento (ruido filtrado), salpicadura con gota, explosión,
  hundido descendente, bocina al empezar y fanfarria al ganar.
  Interruptor en el menú; si el audio falla, el juego sigue.

## Controles

Una sola fuente: índices raw H700 probados (A=4 B=5 Y=6 X=7
L1=8 R1=9 Select=10 Start=11), cruceta y stick con repetición.
Rótulos físicos en guía y menús.

## Guardado

Ajustes, marcador histórico y partida local (flotas, disparos,
turno y reglas) en el directorio de guardado de LÖVE dentro de
`barcos/conf`. La partida se guarda tras cada disparo y se
recupera desde el menú; en 2P se recupera con pantalla de pase.

## Pruebas

- `tests.lua` (lua a secas): colocación y no tocarse, 50 flotas
  aleatorias codificables, agua/tocado/hundido/ganador,
  codificación de disparos, simulación IA por niveles,
  persecución y prolongación de línea, protocolo LAN. ALL PASS.
- `harness.lua` con mando falso (LÖVE 11.5 local y 11.3 en el
  Oracle): menú, tema/estilo/nivel persistentes, colocación a
  mano, deshacer, girar, flota al azar, pista, intercambio de
  disparos, pausa, guardar/continuar y partida completa contra
  IA difícil. DONE ALL PASS, capturas revisadas (se corrigieron
  solapes de banner/estado y glifos que la fuente no tiene).
- `harness-lan.lua` anfitrión + invitado en localhost: conexión,
  colocación oculta, partida completa validada en ambos lados
  (83/86 disparos), tablero rival oculto al invitado, revancha
  recolocando y retirada. DONE ALL PASS en los dos procesos.

## Paquete

`barcos-portmaster-v1.zip` con `Barcos.sh`, `barcos/gamedata`
(código), portada y captura propias, guía y README;
`port.json` esquema 4, porter Smok, sin nombre real ni nombre del asistente
dentro ni en el nombre del zip. Runtime `love_11.5` de
PortMaster, no se empaqueta el motor.

## Pendiente de hardware

Rótulos físicos, audio en Knulli, descubrimiento LAN entre
consolas reales (si falla, IP a mano como en el ajedrez),
sensación de las animaciones y ROCKNIX. Sin publicar hasta el
visto bueno en la RG40XX H.
