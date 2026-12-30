# Hundir los barcos para PortMaster

El clásico de papel cuadriculado en español y todo con mando, en
el estilo de Juegos del bar. Juego propio en LÖVE (motor, IA e
interfaz nuevos, sin assets externos).

- **Flota clásica** 5-4-3-3-2 en tablero 10×10, barcos sin
  tocarse ni en diagonal, colocación a mano con fantasma
  verde/rojo, giro, deshacer y flota al azar.
- **Contra la máquina** en tres niveles sin trampas: caza al
  azar, caza en damero con persecución de tocados, y densidad de
  probabilidad con memoria de aguas, tocados y hundidos.
- **Dos jugadores** en la misma consola con pantalla de pase
  para no ver la flota rival.
- **LAN entre dos consolas** en la misma Wi-Fi, descubrimiento
  automático o IP a mano, tableros ocultos y anfitrión de
  árbitro que valida turnos y coordenadas.
- **Tocado repite turno** configurable (por defecto sí, como en
  papel), pista del almirante con L1, proyectil con estela,
  salpicadura, explosiones, hundido con burbujas, radar, temas
  de mar y de barcos, sonidos sintetizados, marcador y partida
  guardada.

## Instalación

Copia `barcos-portmaster-v1.zip` en `ports/autoinstall` y abre
PortMaster. Listo para jugar.

## Controles

- Cruceta / stick izquierdo: mover cursor
- **A**: colocar / disparar / confirmar
- **X**: girar barco · **Y**: flota al azar · **B**: deshacer/pausa
- **L1**: pista (solo local) · **L1/R1**: en menús cambiar opción
- **Start**: pausa · **Select+Start**: salir

En pausa: **X** reinicia la partida local o te retira en LAN,
**A** guarda y sale al menú.

## Estado

v1 sin probar en hardware: lógica e IA, controles con mando
falso y LAN entre dos instancias probados en el taller.
Pendiente confirmar en consola los rótulos, el audio en Knulli y
el descubrimiento LAN entre consolas de verdad.
