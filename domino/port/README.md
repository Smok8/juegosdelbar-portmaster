# Dominó para PortMaster

El dominó español por parejas de toda la vida, en español y todo
con mando, en el estilo de las apps de mesa de HeyPuter del
taller. Juego propio en LÖVE (motor, IA e interfaz nuevos, sin
assets externos).

- **Parejas 1+3 contra 2+4**, 28 fichas doble-seis, siete por
  jugador y sin robo: quien no puede poner, pasa.
- **Salida con el doble seis** en la primera mano, apertura por
  turno en las siguientes, **cierre** tras cuatro pases y puntos
  de las fichas rivales, a 50/100/200/300.
- **Mesa de 4 en la misma consola** mezclando humanos e IA, con
  pantalla de pase de consola para no enseñar la mano.
- **LAN hasta 4 consolas** en la misma Wi-Fi, con descubrimiento
  automático o IP a mano, IA de relleno, manos ocultas de verdad
  y relevo por IA si alguien abandona.
- IA en tres niveles que deduce de los pases; la difícil simula
  manos posibles antes de decidir, sin mirar las tuyas.
- Animación de fichas, temas de tapete y de fichas, sonidos,
  marcador histórico y partida guardada para continuar.

## Instalación

Copia `domino-portmaster-v1.zip` en `ports/autoinstall` y abre
PortMaster. Listo para jugar.

## Controles

- Cruceta / stick izquierdo: elegir ficha
- **A**: poner / confirmar extremo / pasar si no hay jugada
- **X**: cambiar extremo o saltar a ficha jugable · **Y**: pasar
- **L1**: pista (solo en esta consola)
- **L1/R1**: en menús cambiar opción
- **B / Start**: pausa · **Select+Start**: salir

En pausa: **X** reinicia la partida local o abandona la mesa
LAN, **A** sale al menú.

## Estado

v1 sin probar en hardware: lógica, controles con mando falso y
LAN entre varias instancias probados en el taller. Pendiente
confirmar en consola los rótulos, el audio en Knulli y el
descubrimiento LAN entre consolas de verdad.
