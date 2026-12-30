# Hundir los barcos — cómo se juega

El clásico de papel cuadriculado, en consola y en español. Cada
jugador esconde su flota en un tablero de 10×10 y por turnos se
dispara a una coordenada del rival: **agua**, **tocado** o
**tocado y hundido**. Gana quien hunda antes los cinco barcos
enemigos.

## La flota

| Barco | Casillas |
|---|---:|
| Portaaviones | 5 |
| Acorazado | 4 |
| Crucero | 3 |
| Submarino | 3 |
| Patrullero | 2 |

Son 17 casillas de barco en 100 de mar.

## Colocar la flota

1. Mueve el barco fantasma con la **cruceta o el stick**.
2. **X** gira el barco entre horizontal y vertical. El fantasma
   verde cabe; el rojo, no.
3. **A** coloca el barco. **B** deshace el último colocado.
4. **Y** coloca al azar los barcos que queden, por si quieres
   empezar ya.

Reglas de colocación, como en el papel de toda la vida: barcos en
línea recta, sin salirse y **sin tocarse entre sí, ni siquiera en
diagonal**. Así, cuando hundes uno, sabes que alrededor solo hay
agua.

## Disparar

- Tu tablero va a la izquierda y las **aguas enemigas** a la
  derecha, con su barrido de radar.
- Apunta con la cruceta: la coordenada (por ejemplo **E5**) se ve
  arriba a la derecha. **A** dispara.
- **Agua**: anillo blanco. **Tocado**: explosión. **Hundido**: el
  barco rival se revela y se hunde con burbujas.
- No puedes repetir una casilla ya disparada.
- Debajo de cada tablero, el estado de cada flota con sus
  casillas: verde a flote, rojo tocado.

### Tocado repite turno

Por defecto, como se juega en papel en España, **si tocas sigues
disparando** hasta fallar. Si prefieres un disparo por turno, como
en el juego de mesa comercial, apágalo en el menú en
**«Tocado repite turno: no»**. En LAN manda el ajuste del
anfitrión.

## Modos

### Contra la máquina

Tres niveles, y no hacen trampas: solo saben lo que han disparado.

- **Fácil**: caza al azar y a veces persigue un tocado; se
  despista como un primo pequeño.
- **Medio**: caza en damero y, cuando toca, rodea el tocado y
  prolonga la línea si hay dos seguidos.
- **Difícil**: calcula la densidad de probabilidad de todas las
  colocaciones posibles de los barcos que te quedan, teniendo en
  cuenta aguas, tocados y hundidos. Es un almirante serio: hunde
  una flota en unos 40 disparos de media.

En este modo, **L1** te da la **pista del almirante**: la casilla
que dispararía la IA difícil con lo que tú sabes.

### Dos jugadores en la misma consola

Cada uno coloca su flota con **pantalla de pase** para que el otro
no mire, y en batalla la consola se pasa cuando cambia el turno.
Si tocas y repites, no hay pase: sigues tú.

### LAN entre dos consolas

1. Una consola elige **LAN: crear partida** y dice su IP.
2. La otra elige **LAN: unirse**: la partida aparece sola en la
   misma Wi-Fi, o se conecta a la IP guardada o escrita a mano.
3. El anfitrión pulsa **A** para empezar. Cada uno coloca su flota
   en su consola; nadie ve el tablero rival, solo los resultados
   de los disparos. El anfitrión arbitra y valida turnos y
   coordenadas.
4. Al terminar, **A** en ambas consolas pide revancha y se vuelve
   a colocar flota, alternando quién empieza.

## Consejos de almirante

- **Caza en damero**: el barco más pequeño ocupa 2, así que
  disparando en casillas alternas no se te escapa ninguno.
- **Al tocar, rodea**: el resto del barco está en línea con el
  tocado. Con dos tocados seguidos, prolonga los extremos.
- **Al hundir, descarta el perímetro**: como los barcos no se
  tocan, todo lo que rodea a un hundido es agua segura. No
  desperdicies disparos ahí.
- **Coloca con cabeza**: pegados al borde y en esquinas cuesta
  más encontrarlos con caza en damero; separados y con
  orientaciones mezcladas, tu flota da menos pistas.
- Contra la IA difícil, evita patrones: ni todos horizontales ni
  una fila de barcos alineados.

## Controles

- **Cruceta / stick izquierdo**: mover cursor
- **A**: colocar barco / disparar / confirmar
- **X**: girar barco al colocar
- **Y**: flota al azar al colocar
- **B**: deshacer barco / pausa
- **L1**: pista del almirante (solo contra la máquina y 2P local)
- **L1/R1**: en menús, cambiar opción
- **Start**: pausa · **Select+Start**: salir

En pausa: **X** reinicia la partida local o te retira en LAN,
**A** guarda y sale al menú (en local).

## Guardar y marcador

La partida local se guarda sola tras cada disparo: sal por la
pausa y en el menú aparecerá **Continuar partida**. El marcador
histórico cuenta victorias del Jugador 1 y del Jugador 2/máquina;
pulsando **A** sobre él se pone a cero.

## Instalación

Copia `barcos-portmaster-v1.zip` en `ports/autoinstall` y abre
PortMaster. Listo para jugar, sin datos extra.
