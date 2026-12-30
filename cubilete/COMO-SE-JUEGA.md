# Cubilete — cómo se juega

El cubilete de toda la vida, en la consolita: cinco dados de póker,
un vaso para agitarlos y una mesa de dos a cuatro jugadores. No hay
dinero ni apuestas, solo rondas: gana la partida quien llegue antes
al número de rondas pactado.

## Los dados

Cada dado lleva las seis caras altas de la baraja, de mayor a menor:

**As · K (rey) · Q (reina) · J (jota) · roja (10) · negra (9)**

La roja y la negra son los nombres de bar de toda la vida para el 10
y el 9. No hay palos, así que no existe el color: solo cuentan los
valores que se repiten y las escaleras.

## Las jugadas, de mayor a menor

| Jugada | Qué es | Ejemplo |
|---|---|---|
| **Repóker** | Los cinco dados iguales | As As As As As |
| **Póker** | Cuatro iguales | K K K K 9 |
| **Full** | Un trío y una pareja | Q Q Q 10 10 |
| **Escalera** | Cinco valores seguidos | 10 J Q K As |
| **Trío** | Tres iguales | J J J As 9 |
| **Doble pareja** | Dos parejas distintas | Q Q 10 10 As |
| **Pareja** | Dos iguales | K K As J 9 |
| **Nada** | Sin repeticiones ni escalera | As Q J 10 9 |

Solo hay dos escaleras posibles: la **mayor** (10-J-Q-K-As) y la
**menor** (9-J-Q-K, o sea negra-roja-J-Q-K). La mayor gana a la menor,
y el full gana a la escalera, como en el póker de cartas.

Si dos jugadores sacan la misma jugada, desempata primero el grupo
que la forma (un trío de reyes gana a un trío de jotas; en el full
manda el trío y luego la pareja; en la doble pareja, la pareja alta
y luego la baja) y después los dados sueltos, de mayor a menor. Si
todo coincide, la ronda queda empatada y nadie suma.

## Cómo va una ronda

1. Abre un jugador, que rota en cada ronda. Agita el cubilete y tira
   los cinco dados.
2. Aparta los dados que te sirvan y vuelve a tirar el resto. Tienes
   **hasta tres tiradas** en total: la inicial y dos relanzamientos.
   Puedes plantarte antes si te gusta lo que hay.
3. Al plantarte (o agotar la tercera tirada) tu jugada queda cerrada
   a la vista de la mesa.
4. Cuando todos han jugado, la mejor jugada se lleva la ronda.
   Quien llegue antes a las rondas pactadas (3, 5, 7 o 10) gana la
   partida.

Ojo con el orden: quien juega después ve la jugada a batir, y eso
cambia las decisiones. Si ya vas ganando a todos los que han cerrado,
a veces lo listo es plantarse con una pareja decente en vez de
perseguir el full y quedarte en nada.

## Modos de mesa

- **En esta consola**: de 2 a 4 asientos, cada uno humano o IA, en
  cualquier mezcla. Los humanos se pasan la consola por turnos. La
  IA tiene tres niveles: Fácil se despista como en el bar, Medio
  calcula el mejor relanzamiento y Difícil mira todas las opciones
  hasta el final del turno, teniendo en cuenta la jugada a batir.
- **LAN**: hasta 4 consolas en la misma Wi-Fi. Una crea la mesa y
  las demás se unen (se encuentran solas o metiendo la IP a mano).
  El anfitrión puede añadir IA de relleno hasta completar cuatro, y
  empieza cuando la mesa está lista. Al acabar cada ronda, cada uno
  pulsa A cuando esté listo para la siguiente.

## Controles

- **Cruceta / stick**: elegir dado (en menús, moverse)
- **A**: agitar y tirar la primera vez · apartar o soltar el dado
  elegido · confirmar en menús
- **X**: volver a tirar los dados no apartados
- **Y**: plantarse con la jugada actual
- **L1**: pista de qué apartar (solo en esta consola)
- **L/R**: cambiar la opción en menús; en la sala LAN, IA de relleno
- **B / Start**: pausa
- **Select+Start**: salir

En pausa puedes reiniciar la partida local, retirarte en LAN o salir
al menú. La partida local queda guardada para continuarla, y el
marcador histórico de rondas ganadas por asiento se conserva entre
sesiones.

## Consejos de barra

- Con pareja alta y dos tiradas por delante, aparta la pareja y a
  buscar el trío: sale más a menudo de lo que parece.
- Con doble pareja, aparta las dos parejas y tira un dado: tienes
  una opción entre tres de cerrar el full en cada relanzamiento.
- La escalera solo compensa perseguirla con cuatro seguidos ya en la
  mano. Con tres, casi siempre renta más buscar parejas.
- Si juegas el último y la jugada a batir es floja, no te compliques:
  planta en cuanto la superes.
- El repóker de ases es el mito de la mesa: con tres tiradas bien
  jugadas sale en torno a una de cada veinte rondas. Cuando salga,
  que conste en acta.

## Instalación

Copia `cubilete-portmaster-v1.zip` en `ports/autoinstall` y abre
PortMaster. Listo para jugar, sin archivos extra.
