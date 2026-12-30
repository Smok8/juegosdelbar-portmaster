# Los chinos para PortMaster

El juego de bar de las monedas en el puño, en español y todo con
mando, en el estilo de Juegos del bar. Juego propio en LÖVE
(motor, IA e interfaz nuevos, sin assets externos).

- **Mesa de 2 a 4 jugadores** mezclando humanos e IA en la misma
  consola, con pase de consola para esconder el puño.
- **LAN hasta 4 consolas** en la misma Wi-Fi, con descubrimiento
  automático o IP a mano, IA de relleno y puños ocultos de verdad.
- Cada uno esconde **0 a 3 monedas**, se canta el total por turnos
  sin repetir número y gana la mano quien acierta.
- Partidas **a 2 manos**, **a 5 manos** o a **retirar moneda**.
- IA en tres niveles que farolea y recuerda cómo escondes y cómo
  cantas, puños que se abren con tintineo, temas de tapete y de
  monedas, marcador y partida guardada.

## Instalación

Copia `chinos-portmaster-v1.zip` en `ports/autoinstall` y abre
PortMaster. Listo para jugar.

## Controles

- Cruceta / stick izquierdo: elegir monedas o número
- **A**: confirmar puño / cantar / seguir
- **L1**: pista al cantar (solo en esta consola)
- **L1/R1**: en menús cambiar opción
- **B / Start**: pausa · **Select+Start**: salir

En pausa: **X** reinicia la partida local o te retira en LAN,
**A** guarda y sale al menú.

## Estado

v1 sin probar en hardware: lógica, controles con mando falso y LAN
entre varias instancias probados en el taller. Pendiente confirmar
en consola los rótulos, el audio en Knulli y el descubrimiento LAN
entre consolas de verdad.
