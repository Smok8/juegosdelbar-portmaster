# Cubilete para PortMaster

El cubilete de dados de póker de toda la vida, en español y todo con
mando, en el estilo de las apps de mesa de HeyPuter del taller.
Juego propio en LÖVE (motor, IA e interfaz nuevos, sin assets
externos).

- **Mesa de 2 a 4 jugadores** mezclando humanos e IA en la misma
  consola, en cualquier combinación de asientos.
- **LAN hasta 4 consolas** en la misma Wi-Fi, con descubrimiento
  automático o IP a mano, IA de relleno si el anfitrión quiere,
  retirada y revancha.
- Cinco dados **As, K, Q, J, roja (10) y negra (9)**, hasta tres
  tiradas por turno apartando dados y plantándose cuando convenga.
- Jugadas de repóker a nada con desempates de póker, animación de
  cubilete agitándose y dados rodando con su sonido.
- IA en tres niveles que calcula qué apartar, marcador de rondas e
  histórico, temas de tapete y de dados, sonidos y partida guardada
  para continuar.

## Instalación

Copia `cubilete-portmaster-v1.zip` en `ports/autoinstall` y abre
PortMaster. Listo para jugar.

## Controles

- Cruceta / stick izquierdo: elegir dado
- **A**: tirar la primera vez / apartar o soltar dado / confirmar
- **X**: volver a tirar · **Y**: plantarse
- **L1**: pista de qué apartar (solo en esta consola)
- **L1/R1**: en menús cambiar opción
- **B / Start**: pausa · **Select+Start**: salir

En pausa: **X** reinicia la partida local o te retira en LAN,
**A** sale al menú.

## Estado

v1 sin probar en hardware: lógica, controles con mando falso y LAN
entre varias instancias probados en el taller. Pendiente confirmar
en consola los rótulos, el audio en Knulli y el descubrimiento LAN
entre consolas de verdad.
