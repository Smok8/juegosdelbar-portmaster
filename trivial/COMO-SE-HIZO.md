# Trivial — cómo se ha hecho

Juego propio desde cero en LÖVE 11.5, español, 640×480, estilo
Juegos del bar, sin assets externos. Nombre «Trivial» a secas,
tablero y arte originales: no se usa marca, tablero, quesitos ni
preguntas de ningún juego comercial.

## Comprobación previa

Buscado en PortMaster (web y catálogo) por trivial, quiz y
variantes: no aparece un juego de preguntas con tablero de
quesitos. Rebuscar en la app de la consola antes de publicar.

## Diseño

- Tablero circular de 36 casillas: 6 sedes de quesito (una por
  categoría, cada 6 casillas), 6 casillas «tira otra vez» y 24 de
  categoría rotando. Tras tirar el dado se elige sentido
  (izquierda/derecha) viendo la casilla destino de cada lado:
  la decisión de ruta es parte del juego.
- Acierto = sigues tirando; fallo o tiempo agotado = pasa turno.
  Quesito solo en sede de su categoría. Con los quesitos del modo
  (rápido 3, clásico 6), la siguiente sede es pregunta final.
- 1-4 asientos humano/IA/vacío en la misma consola. Sin LAN en v1:
  el juego es de sobremesa pasándose la consola; LAN queda como
  posible ampliación.

## Preguntas y licencia

360 preguntas originales escritas para este juego (60 por
categoría: Geografía, Historia, Arte y literatura, Ciencia y
naturaleza, Deportes y ocio, Espectáculos; 20 fáciles, 20 medias
y 20 difíciles por categoría), opción múltiple con la correcta
barajada al preguntar y sin repetir dentro de la partida hasta
agotar la categoría. Hechos atemporales y verificables; no se ha
copiado ninguna base comercial ni de terceros, así que la base es
del propio proyecto y se puede ampliar en el repo. Formato en
`game/questions.lua`: `{q=..., a={correcta, mal, mal, mal}, d=1..3}`.

## IA

Tres niveles (fácil/medio/difícil). Al elegir sentido valora la
sede que le falta, la sede final si ya tiene los quesitos, su
acierto histórico por categoría y las casillas de tirar otra vez.
Al responder, probabilidad de acierto según nivel y dificultad de
la pregunta (fácil 45 %, medio 62 %, difícil 78 % base, ± por
dificultad), sin mirar la respuesta correcta.

## Presentación

Peones que saltan casilla a casilla, dado animado, quesito central
que se rellena, explosión de color al ganar quesito, confeti al
ganar, temporizador con barra y aviso sonoro, cuatro temas,
sonidos sintetizados (dado, pasos, acierto, fallo, quesito,
victoria), estadísticas por categoría y racha máxima, marcador
por asiento entre sesiones y partida guardada tras cada turno.
Sin JIT, como el resto de la colección.

## Controles

Una sola fuente raw H700 (A=4 B=5 Y=6 X=7 L1=8 R1=9 Select=10
Start=11): cruceta/stick menús, sentido y respuesta; A tirar,
confirmar y responder; L1/R1 cambiar opciones; Start pausa;
Select+Start salir. Glifos ★/↻/▶ sustituidos por Q/+/>, que la
fuente por defecto de LÖVE no los trae (cazado en capturas).

## Pruebas

- `tests.lua`: tablero (6 sedes, 6 tira-otra-vez, 24 categoría),
  destinos con vuelta, quesito/acierto/fallo/final/victoria,
  modo rápido, estadísticas, IA busca sede, probabilidades y
  simulación, y las 360 preguntas (conteo, dificultades, sin
  duplicadas ni respuestas repetidas): ALL PASS.
- `harness.lua` con mando falso (índices raw H700) en LÖVE 11.5 +
  Xvfb: menú, tema, asientos, partida humano contra IA con
  turnos completos, pausa, guardar/continuar y partida rápida
  completa hasta ganar: DONE ALL PASS. Capturas revisadas;
  corregidos solapes de menú/panel y glifos ausentes. Dos fallos
  cazados: `return` como clave de tabla sin corchetes y falta de
  `love.joystickreleased`.
- El harness prueba lógica y estados; no prueba rótulos físicos,
  GPU Mali ni audio en Knulli.

## Pendiente

Prueba en RG40XX H (rótulos, audio, legibilidad de preguntas
largas), ROCKNIX sin probar, LAN no incluida en v1, y ampliar la
base de preguntas en futuras versiones.
