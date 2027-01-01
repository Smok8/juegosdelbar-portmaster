# Mini Guay — cómo se ha hecho

Octavo juego de Juegos del bar, propio desde cero en LÖVE, español
640×480, sin assets externos. Recreación con arte propio de la
tragaperras de visores luminosos de los bares españoles de los 80,
sin copiar arte, logos ni sonidos de ningún fabricante. Créditos
ficticios, sin dinero real.

## Investigación

La máquina recordada es la CIRSA Mini Guay (hacia 1982). Fuentes
consultadas: el artículo de teknoPLOF sobre la Mini Super Fruits
(1981), que explica la tecnología compartida con la Mini Guay —
visores sin rodillos físicos: láminas de plástico transparente con
muescas formando la figura, iluminadas por lámparas de 12 V, con
efecto de puntos de luz; 7 figuras por visor y 14 lámparas— y
anuncios de segunda mano de la Mini Guay: monedas de 25 y 100
pesetas, jackpot de 5000 pesetas y juego de Doble o Nada.

De ahí salen las decisiones: tres visores con figuras dibujadas con
vectores y un velo de puntos de luz encima, apuestas 25/50/100,
premio gordo de 5000 con la apuesta de 25 (tres manzanas x200) y
Doble o Nada rojo/negro. Los símbolos son los clásicos de fruta,
campana, BAR y 7, dibujados desde cero; la manzana es genérica, sin
logo de fabricante.

Antes de construir se buscó en PortMaster: no aparece tragaperras de
rodillos clásica (sí existe Luck be a Landlord, que es otra cosa).
Rebuscar en la app antes de publicar.

## Motor

`game/engine.lua` sin dependencias: 9 símbolos, tiras de 20
posiciones por visor con frecuencias distintas, tabla de premios por
multiplicador, cereza a la izquierda devuelve la apuesta y Doble o
Nada por carta. Retorno teórico exacto recorriendo las 8000
combinaciones: **77,4 %**, con premio en el 22 % de las tiradas.
Generoso para ser de bar, que los créditos son de mentira.

## Presentación y sonido

Mueble crema y rojo, marquesina con bombillas alternas que parpadean
al ganar, visores con línea de premio, plan de ganancias, contadores
de créditos/apuesta/premio/bandeja, botones luminosos según lo que
puedes pulsar, bandeja con monedas y moneda cayendo al tirar. Los
visores giran con las figuras pasando y paran uno a uno con golpe
seco. Sonido todo sintetizado: moneda, tics del giro, parada,
fanfarria de premio y bajada al perder el Doble o Nada.

Controles una sola fuente raw H700 (A=4 B=5 Y=6 X=7 L1=8 R1=9
Select=10 Start=11), cruceta por hat. Persistencia de créditos,
bandeja, apuesta, sonido y estadísticas en el directorio de guardado
de LÖVE.

La portada lleva el subtítulo «TRAGAPERRAS» a secas.

## Pruebas

- `tests.lua`: 22 PASS — premios, tiras, spin con rng controlado,
  Doble o Nada y RTP exacto.
- `harness.lua` con mando falso raw H700 en LÖVE 11.5 + Xvfb:
  menú, apuesta con X y cruceta, tirada forzada de premio gordo
  (5000), Doble o Nada ganado (10000), cobro a bandeja, bandeja a
  créditos, tirada sin premio, pausa, ayuda. ALL PASS.
- Capturas revisadas; corregidos el solape de la línea de cereza en
  el plan de ganancias y el mensaje inferior, que quedaba oscuro.

## Pendiente de hardware

Rótulos físicos, audio en Knulli, sensación del giro y ROCKNIX.
Publicada en v1; prueba en la RG40XX H pendiente de confirmar.
