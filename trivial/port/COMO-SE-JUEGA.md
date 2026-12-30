# Trivial — cómo se juega

El juego de preguntas de sobremesa, en la consola: tablero circular,
dado, seis categorías y quesitos por conseguir. De 1 a 4 jugadores en
la misma consola, mezclando humanos e IA en cualquier asiento.

## Objetivo

Consigue los quesitos de las categorías y acierta la pregunta final.
En modo **rápido** bastan 3 quesitos; en modo **clásico**, los 6.

## Las categorías

- 🔵 **Geografía** · 🟡 **Historia** · 🟣 **Arte y literatura**
- 🟢 **Ciencia y naturaleza** · 🟠 **Deportes y ocio** · 🩷 **Espectáculos**

## Un turno, paso a paso

1. Pulsa **A** para tirar el dado.
2. Elige sentido con **izquierda/derecha**: la pantalla te dice en qué
   casilla caerías por cada lado (categoría, sede de quesito ★ o
   «tira otra vez»). Confirma con **A**.
3. Tu peón avanza saltando casillas y cae:
   - **Casilla de color**: pregunta de esa categoría.
   - **Sede ★**: pregunta de quesito. Si aciertas, te llevas el
     quesito de ese color (si ya lo tienes, cuenta como acierto normal).
   - **Casilla blanca ↻**: tiras otra vez sin pregunta.
4. Responde con la cruceta y **A** entre las cuatro opciones.
   - **Acierto**: sigues tirando. ¡Las rachas mandan!
   - **Fallo** (o se acaba el temporizador): turno del siguiente.

## La pregunta final

Cuando tienes todos los quesitos que pide el modo, cae en cualquier
sede ★ y acierta su pregunta: partida ganada. Si fallas, sigues en el
tablero y lo intentas en la siguiente sede.

## Modos y ajustes

- **Asientos 1-4**: Humano, IA o Vacío, en cualquier mezcla. Con un
  solo humano contra tres IA, o tú solo contra el tablero.
- **Modo**: rápido (3 quesitos) o clásico (6).
- **Temporizador**: sin límite, 20, 30 o 45 segundos por pregunta.
- **Preguntas**: mixtas o solo fáciles, medias o difíciles.
- **Nivel IA**: fácil, medio o difícil. La IA elige sentido buscando
  las sedes que le faltan y acierta según su nivel y la dificultad.
- **Tema y sonido**: cuatro ambientes y sonidos sintetizados.

## Estadísticas

El marcador guarda las victorias por asiento entre sesiones. En el
menú, **Estadísticas** muestra partidas y, si hay partida en curso,
aciertos por categoría de cada jugador y su racha máxima: perfecto
para ver en qué categoría flojea cada uno.

## Guardar

La partida se guarda sola tras cada turno. **Start** abre la pausa:
seguir, guardar y salir al menú, o abandonar. Al volver, el menú
ofrece **Continuar partida**.

## Controles

- **Cruceta / stick**: menús, sentido y respuesta
- **A**: tirar, confirmar sentido, responder
- **L1/R1**: cambiar opciones en menús
- **Start**: pausa · **Select+Start**: salir

## Consejos de bar

- Antes de elegir sentido, mira las dos casillas: a veces conviene
  dar la vuelta larga hacia la sede que te falta.
- Si una categoría se te da mal, evítala hasta que no quede otra:
  el tablero premia a quien sabe dónde pisa.
- Con temporizador, lee primero las respuestas: a veces la correcta
  salta a la vista antes que la pregunta.

## Instalación

Copia el zip en `ports/autoinstall`, abre PortMaster y aparecerá
**Trivial** en tu lista. Puedes instalar varios juegos de la
colección a la vez poniendo todos los zip juntos.
