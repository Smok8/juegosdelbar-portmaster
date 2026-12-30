# Dominó por parejas — cómo se juega

El dominó de bar de toda la vida, en la consolita: cuatro
jugadores en dos parejas, tu compañero enfrente, y a colocar
fichas hasta dejar a los rivales con las manos llenas de puntos.

## La mesa

- Juego **doble-seis de 28 fichas**: todas las combinaciones del
  blanco (0) al seis. Cada ficha vale la suma de sus dos mitades:
  el 6-5 vale 11, el doble blanco vale 0.
- **Parejas fijas**: asientos 1+3 contra 2+4. En el menú eliges
  qué asientos lleva una persona y cuáles la IA; por defecto tú
  eres el 1 y la IA hace de compañero y de rivales.
- Se reparten **7 fichas a cada uno** y no sobra ninguna: no se
  roba. Si no puedes poner, pasas.
- La partida es a **puntos pactados** (50, 100, 200 o 300; por
  defecto 100), sumando mano tras mano.

## Cómo va una mano

1. **Salida.** En la primera mano sale quien tiene el **doble
   seis**, y tiene que ponerlo. En las siguientes abre por turno
   el siguiente asiento, con la ficha que quiera.
2. **Turnos.** Cada jugador pone una ficha que encaje con alguno
   de los **dos extremos** de la cadena, juntando mitades iguales.
   Los dobles van atravesados. Si tu ficha encaja en los dos
   extremos, tú eliges cuál.
3. **Pasar.** Si ninguna ficha tuya encaja, pasas. Ojo: pasar
   cuenta información, porque los demás saben que no tienes
   ninguno de los dos palos abiertos. El marcador te recuerda qué
   palos falla cada asiento.
4. **Fin de la mano**, de dos maneras:
   - **Dominó**: un jugador pone su última ficha y su pareja gana
     la mano.
   - **Cierre (tranque)**: cuatro pases seguidos, nadie puede
     poner. Gana la pareja que tenga **menos puntos** en la mano.
     Si hay empate, nadie suma.

## Los puntos

La pareja que gana la mano se apunta **los puntos de las fichas
que les quedan a los dos rivales**. Las fichas que le queden a tu
compañero no cuentan ni a favor ni en contra: por eso conviene
que tu compañero se quede ligero aunque tú cargues.

Ejemplo: dominas y a los rivales les quedan el 6-5 y el 2-0 en
una mano y el 4-4 en la otra: sumas 11 + 2 + 8 = 21 puntos.

## Modos

- **En esta consola**: mezcla humanos e IA en los cuatro asientos.
  Si juega más de una persona, la consola se pasa de mano en mano
  con una pantalla de aviso para que nadie vea la mano ajena.
- **LAN hasta 4 consolas** en la misma Wi-Fi: una crea la mesa y
  las demás se unen (descubrimiento automático o IP a mano). La
  IA rellena los asientos que falten hasta cuatro. Cada consola
  solo ve su mano; al terminar la mano se revelan todas. Si
  alguien abandona, la IA lleva su asiento y la partida sigue.
- **Nivel IA**: Fácil se despista; Medio juega con cabeza
  (suelta puntos, cuida los dobles, apoya al compañero y tapa a
  los rivales según los pases); Difícil además imagina las manos
  posibles de los demás a partir de lo jugado y los pases, y
  simula el resto de la mano antes de decidir. No mira tus
  fichas: deduce, como un jugador de bar con memoria.

## Controles

- **Cruceta / stick izquierdo**: elegir ficha de tu mano. Las
  jugables van marcadas en verde; las que no encajan se apagan.
- **A**: poner la ficha elegida. Si encaja en los dos extremos,
  la primera pulsación elige extremo (izquierda) y la segunda
  confirma. Si no tienes jugada, A también pasa.
- **X**: cambiar de extremo cuando encaja en los dos; si no,
  salta a la siguiente ficha jugable.
- **Y**: pasar (solo si no tienes jugada; si la tienes, no te
  deja).
- **L1**: pista de qué pondría la IA difícil (solo en esta
  consola).
- **B / Start**: pausa. En pausa, **X** reinicia la partida
  local o abandona la mesa LAN, y **A** sale al menú (la partida
  local queda guardada para continuar).
- **Select+Start**: salir del juego.
- En menús, **L/R** o cruceta izquierda/derecha cambia la opción.

## Consejos de mesa

- **Sal por tu palo fuerte**: si tienes muchos seises, abre con
  seis; obligas a los rivales a gastar los suyos y tu compañero
  sabe dónde apoyarte.
- **Suelta pronto los dobles gordos**: un doble que se queda
  ahorcado cuando su palo se cierra cuenta entero en tu contra.
- **Escucha los pases**: si el rival de tu derecha falló a
  treses, déjale un tres en su extremo y le obligas a pasar otra
  vez; si falló tu compañero, no le dejes ese palo.
- **Cierra solo si vas ligero**: provocar el cierre con la mano
  cargada es regalar la mano. Cuenta tus puntos y mira cuántas
  fichas le quedan a tu compañero.
- **Juega para tu compañero**: a veces la mejor jugada no es la
  que más puntos suelta, sino la que deja el extremo que él
  tiene y los rivales no.

## Instalación

Copia `domino-portmaster-v1.zip` en `ports/autoinstall` y abre
PortMaster. Listo para jugar; la partida local, los ajustes y el
marcador histórico se guardan solos.
