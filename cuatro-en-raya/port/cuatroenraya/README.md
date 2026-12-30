# Cuatro en raya para PortMaster

El clásico de las fichas que caen, en español y todo con mando, en el
estilo de las apps de mesa de HeyPuter del taller. Juego propio en
LÖVE (motor, IA e interfaz nuevos, sin assets externos).

- **Contra la máquina** en cuatro niveles: Fácil, Medio, Difícil y
  Experto (minimax con poda alfa-beta).
- **Dos jugadores** en la misma consola.
- **LAN** entre dos consolas en la misma Wi-Fi, con descubrimiento
  automático o IP a mano, tablas, rendición y revancha.
- Marcador guardado, reloj opcional por jugador, deshacer, pista,
  temas de tablero y fichas, sonidos y continuar partida guardada.

## Instalación

Copia `cuatroenraya-portmaster-v1.zip` en `ports/autoinstall` y abre
PortMaster. Listo para jugar.

## Controles

- Cruceta / stick izquierdo: elegir columna
- **A**: soltar ficha / confirmar · **B**: pausa / atrás
- **X**: deshacer · **Y**: pista (no en LAN)
- **L1/R1**: en menús cambiar opción · **Start**: pausa
- **Select+Start**: salir

En pausa LAN: **X** rendirse, **Y** ofrecer tablas, **A** salir.

## Estado

v1 sin probar en hardware: lógica, controles con mando falso y LAN
entre dos instancias probados en el taller. Pendiente confirmar en
consola los rótulos, el audio, el descubrimiento LAN entre dos
consolas y cuánto tarda el nivel Experto en pensar.
