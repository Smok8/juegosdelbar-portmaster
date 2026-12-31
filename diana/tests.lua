-- tests.lua -- Pruebas del motor de Diana (game/engine.lua).
-- Uso: lua tests.lua   (desde cualquier directorio)
-- Imprime PASS/FAIL por prueba y sale con código 0 si todo pasa, 1 si no.

local here = (arg and arg[0] or "tests.lua"):match("^(.*)/[^/]*$") or "."
local E = dofile(here .. "/game/engine.lua")

local passed, failed = 0, 0
local function check(name, cond, detail)
  if cond then
    passed = passed + 1
    print("PASS " .. name)
  else
    failed = failed + 1
    print("FAIL " .. name .. (detail and (" -- " .. tostring(detail)) or ""))
  end
end
local function eq(name, got, want)
  check(name, got == want, "esperado " .. tostring(want) .. ", obtenido " .. tostring(got))
end

local function players(n)
  local ps = {}
  for i = 1, n do
    ps[i] = { kind = (i % 2 == 1) and "human" or "ai", seat = i }
  end
  return ps
end

-- Aplica dardos (cadenas "T20" etc.) y devuelve el último evento.
local function throw(game, list)
  local ev
  for i = 1, #list do
    local err
    ev, err = game:applyDart(list[i])
    if not ev then error("applyDart(" .. tostring(list[i]) .. ") falló: " .. tostring(err), 2) end
  end
  return ev
end

local function setRemaining(game, idx, rem)
  local p = game.players[idx]
  p.remaining, p.score, p.points = rem, rem, 0
  if game.current == idx then
    game.turnStartRemaining = rem
    game.turnPoints = 0
  end
end

local function aiLabel(game, idx)
  local x, y, R = E.aiTarget(game, idx)
  return E.scoreAt(x, y, R).label, R
end

local function run()

----------------------------------------------------------------------
-- Orden, modos y geometría
----------------------------------------------------------------------
eq("ORDER estándar", table.concat(E.ORDER, ","),
   "20,1,18,4,13,6,10,15,2,17,3,19,7,16,8,11,14,9,12,5")
eq("MODES: 6 modos", #E.MODES, 6)
eq("MODES: ids en orden", E.MODES[1].id .. "," .. E.MODES[2].id .. "," ..
   E.MODES[3].id .. "," .. E.MODES[4].id .. "," .. E.MODES[5].id .. "," ..
   E.MODES[6].id, "301,501,cricket,countup,shanghai,reloj")
check("MODES: mapa por id", E.MODES.cricket == E.MODES[3] and E.MODES.reloj.name == "Reloj")
eq("MODES: countup 8 rondas", E.MODES.countup.rounds, 8)
eq("MODES: shanghai 7 rondas", E.MODES.shanghai.rounds, 7)

local h = E.scoreAt(0, 0, 1)
check("centro = DBULL 50", h.num == 25 and h.mult == 2 and h.points == 50
      and h.label == "DBULL" and h.bull == true, h.label)
h = E.scoreAt(0.1, 0, 1)
check("bull exterior = BULL 25", h.num == 25 and h.mult == 1 and h.points == 25
      and h.label == "BULL" and h.bull == true, h.label)
h = E.scoreAt(0, -1.5, 1)
check("fuera = MISS 0", h.num == 0 and h.mult == 0 and h.points == 0
      and h.label == "MISS" and h.bull == false, h.label)
eq("arriba = 20", E.scoreAt(0, -0.78, 1).label, "20")
eq("derecha = 6", E.scoreAt(0.78, 0, 1).label, "6")
eq("abajo = 3", E.scoreAt(0, 0.78, 1).label, "3")
eq("izquierda = 11", E.scoreAt(-0.78, 0, 1).label, "11")
eq("vecino horario del 20 = 1",
   E.scoreAt(0.78 * math.sin(math.rad(18)), -0.78 * math.cos(math.rad(18)), 1).num, 1)
eq("vecino antihorario del 20 = 5",
   E.scoreAt(-0.78 * math.sin(math.rad(18)), -0.78 * math.cos(math.rad(18)), 1).num, 5)
eq("R por defecto 1", E.scoreAt(0, -0.97).label, "D20")
eq("R escala", E.scoreAt(0, -194, 200).label, "D20")

-- Bordes radiales exactos (R=100, hacia arriba = sector 20).
local radial = {
  { -7, "DBULL" }, { -7.1, "BULL" }, { -16, "BULL" }, { -16.1, "20" },
  { -52.9, "20" }, { -53, "T20" }, { -62, "T20" }, { -62.1, "20" },
  { -93.9, "20" }, { -94, "D20" }, { -100, "D20" }, { -100.1, "MISS" },
}
local bad = nil
for i = 1, #radial do
  local got = E.scoreAt(0, radial[i][1], 100).label
  if got ~= radial[i][2] then bad = radial[i][1] .. ": " .. got .. " ~= " .. radial[i][2] end
end
check("bordes radiales bull/triple/doble", bad == nil, bad)

-- Bordes entre sectores: el borde es del sector siguiente en sentido horario.
local function atAngle(deg, r)
  return E.scoreAt(r * math.sin(math.rad(deg)), -r * math.cos(math.rad(deg)), 1).num
end
check("borde de sector +9° = 1, -9° = 20",
      atAngle(9, 0.78) == 1 and atAngle(-9, 0.78) == 20
      and atAngle(8.9, 0.78) == 20 and atAngle(-9.1, 0.78) == 5)

-- Todas las casillas: el centro de cada una puntúa lo que debe.
bad = nil
for n = 1, 20 do
  for m = 1, 3 do
    local x, y = E.targetFor(n, m)
    local hit = E.scoreAt(x, y, 1)
    if hit.num ~= n or hit.mult ~= m or hit.points ~= n * m then
      bad = n .. "x" .. m .. " -> " .. hit.label
    end
  end
end
check("las 60 casillas numeradas", bad == nil, bad)
local bx, by = E.targetFor(25, 1)
eq("targetFor bull simple", E.scoreAt(bx, by, 1).label, "BULL")
bx, by = E.targetFor(25, 2)
eq("targetFor bull doble", E.scoreAt(bx, by, 1).label, "DBULL")
check("scoreAt con R<=0 da error", not pcall(E.scoreAt, 0, 0, 0))

-- parseHit
check("parseHit formas", E.parseHit("T20").points == 60
      and E.parseHit(" d16 ").label == "D16" and E.parseHit("5").label == "5"
      and E.parseHit("S5").label == "5" and E.parseHit("BULL").points == 25
      and E.parseHit("DBULL").points == 50 and E.parseHit("MISS").points == 0)
check("parseHit inválidos", E.parseHit("T25") == nil and E.parseHit("21") == nil
      and E.parseHit("hola") == nil and E.parseHit(20) == nil)

----------------------------------------------------------------------
-- Creación de partidas
----------------------------------------------------------------------
local g = E.newGame("501", players(2))
check("501: estado inicial", g.mode == "501" and g.current == 1 and g.round == 1
      and g.dartInTurn == 0 and g.dartsLeft == 3 and not g.finished
      and g.players[1].remaining == 501 and g.players[1].score == 501
      and g.doubleOut == true)
check("jugadores: kind/seat conservados",
      g.players[1].kind == "human" and g.players[2].kind == "ai"
      and g.players[2].seat == 2)
g = E.newGame("301", { { kind = "ai", seat = 7, name = "CPU" } }, { doubleOut = false })
check("301: 1 jugador, seat/name, doubleOut=false",
      #g.players == 1 and g.players[1].seat == 7 and g.players[1].name == "CPU"
      and g.players[1].remaining == 301 and g.doubleOut == false)
eq("alias clock -> reloj", E.newGame("clock", players(1)).mode, "reloj")
eq("alias count-up -> countup", E.newGame("count-up", players(1)).mode, "countup")
check("modo desconocido da error", not pcall(E.newGame, "701", players(2)))
check("sin jugadores da error", not pcall(E.newGame, "301", {}))
eq("jugadores por defecto: 2", #E.newGame("301").players, 2)
eq("countup: maxRounds 8", E.newGame("countup", players(2)).maxRounds, 8)
eq("shanghai: maxRounds 7 y objetivo 1",
   E.newGame("shanghai", players(2)).maxRounds
   + E.newGame("shanghai", players(2)).targetNumber, 8)

----------------------------------------------------------------------
-- 301/501: turnos, bust y cierre
----------------------------------------------------------------------
g = E.newGame("501", players(2))
local ev = throw(g, { "T20", "T20", "T20" })
check("501: 180 y cambio de turno", g.players[1].remaining == 321
      and g.current == 2 and g.round == 1 and ev.turnEnded and g.dartInTurn == 0
      and g.dartsLeft == 3 and #g.turnDarts == 0 and #g.history == 3)
throw(g, { "MISS", "MISS", "MISS" })
check("501: ronda 2 tras el último jugador", g.current == 1 and g.round == 2)

g = E.newGame("501", players(4))
throw(g, { "1", "1", "1", "1", "1", "1", "1", "1", "1" })
check("4 jugadores: turno del 4º, ronda 1", g.current == 4 and g.round == 1)
throw(g, { "1", "1", "1" })
check("4 jugadores: ronda 2", g.current == 1 and g.round == 2)

-- Bust por pasarse: se anula el turno entero y se pierden los dardos.
g = E.newGame("301", players(2))
setRemaining(g, 1, 100)
throw(g, { "T20" })
ev = throw(g, { "T20" })
check("bust por pasarse restaura el turno", ev.bust and ev.turnEnded
      and g.players[1].remaining == 100 and g.players[1].points == 0
      and g.current == 2 and g.dartInTurn == 0 and g.history[2].bust == true)

g = E.newGame("301", players(2))
setRemaining(g, 1, 21)
ev = throw(g, { "20" })
check("bust al dejar 1 con doubleOut", ev.bust and g.players[1].remaining == 21
      and g.current == 2)

g = E.newGame("301", players(2))
setRemaining(g, 1, 20)
ev = throw(g, { "20" })
check("bust al cerrar sin doble", ev.bust and not g.finished
      and g.players[1].remaining == 20)

g = E.newGame("301", players(2))
setRemaining(g, 1, 25)
ev = throw(g, { "BULL" })
check("bull simple no cierra con doubleOut", ev.bust and not g.finished)

g = E.newGame("301", players(2))
setRemaining(g, 1, 50)
ev = throw(g, { "DBULL" })
check("bull interior cierra (es doble)", g.finished and g.winner == 1
      and ev.finished and g.players[1].remaining == 0 and g.dartInTurn == 1)
local before = g.totalDarts
local evNil, errNil = g:applyDart("T20")
check("tras terminar, applyDart devuelve nil sin tocar estado",
      evNil == nil and errNil ~= nil and g.totalDarts == before)

g = E.newGame("301", players(2))
setRemaining(g, 1, 40)
throw(g, { "D20" })
check("cierre D20 a mitad de turno", g.finished and g.winner == 1)

g = E.newGame("301", players(2), { doubleOut = false })
setRemaining(g, 1, 21)
ev = throw(g, { "20" })
check("sin doubleOut dejar 1 vale", not ev.bust and g.players[1].remaining == 1)
throw(g, { "1" })
check("sin doubleOut cierra con simple", g.finished and g.winner == 1)

g = E.newGame("301", players(2), { doubleOut = false })
setRemaining(g, 1, 10)
ev = throw(g, { "T20" })
check("sin doubleOut pasarse sigue siendo bust",
      ev.bust and g.players[1].remaining == 10)

-- Tope de rondas en 501: gana el que menos tenga; empate si igualan.
g = E.newGame("501", players(2), { maxRounds = 1 })
throw(g, { "T20", "MISS", "MISS", "MISS", "MISS", "MISS" })
check("501 con tope de rondas: gana el menor resto",
      g.finished and g.winner == 1 and g.round == 1)
g = E.newGame("501", players(2), { maxRounds = 1 })
throw(g, { "MISS", "MISS", "MISS", "MISS", "MISS", "MISS" })
check("501 con tope y empate", g.finished and g.draw and g.winner == nil)

----------------------------------------------------------------------
-- checkoutHint
----------------------------------------------------------------------
local function hintText(rem, darts, doubleOut)
  local seq, text = E.checkoutHint(rem, darts, doubleOut)
  return text
end
eq("checkout 170", hintText(170, 3), "T20 T20 DBULL")
eq("checkout 160", hintText(160, 3), "T20 T20 D20")
eq("checkout 100 en 2", hintText(100, 2), "T20 D20")
eq("checkout 110 en 2", hintText(110, 2), "T20 DBULL")
eq("checkout 50 en 1", hintText(50, 1), "DBULL")
eq("checkout 40 en 1", hintText(40, 1), "D20")
eq("checkout 32 en 1", hintText(32, 1), "D16")
eq("checkout 2 en 1", hintText(2, 1), "D1")
eq("checkout 3 en 2", hintText(3, 2), "1 D1")
for _, bogey in ipairs({ 159, 162, 163, 165, 166, 168, 169 }) do
  check("bogey " .. bogey .. " sin cierre en 3", E.checkoutHint(bogey, 3) == nil)
end
check("checkout imposibles", E.checkoutHint(180, 3) == nil
      and E.checkoutHint(41, 1) == nil and E.checkoutHint(99, 2) == nil
      and E.checkoutHint(1, 3) == nil and E.checkoutHint(0, 3) == nil
      and E.checkoutHint(-5, 3) == nil and E.checkoutHint(40, 0) == nil
      and E.checkoutHint(39, 1) == nil)
eq("checkout 180 sin doubleOut", hintText(180, 3, false), "T20 T20 T20")
eq("checkout 39 sin doubleOut en 1", hintText(39, 1, false), "T13")
eq("checkout 1 sin doubleOut", hintText(1, 1, false), "1")
check("checkout 99 en 3 existe", E.checkoutHint(99, 3) ~= nil)
check("checkout 167/164/161 existen y acaban en bull",
      (hintText(167, 3) or ""):match("DBULL$") ~= nil
      and (hintText(164, 3) or ""):match("DBULL$") ~= nil
      and (hintText(161, 3) or ""):match("DBULL$") ~= nil)

-- Barrido: todo cierre devuelto suma exacto, acaba en doble y usa <= dardos;
-- y todo resto 2..170 no bogey tiene cierre en 3.
local BOGEY = { [159] = true, [162] = true, [163] = true, [165] = true,
                [166] = true, [168] = true, [169] = true }
bad = nil
for rem = 2, 170 do
  local seq = E.checkoutHint(rem, 3)
  if BOGEY[rem] then
    if seq then bad = rem .. " bogey con cierre" end
  elseif not seq then
    bad = rem .. " sin cierre"
  else
    local sum = 0
    for i = 1, #seq do sum = sum + seq[i].points end
    if sum ~= rem or #seq > 3 or seq[#seq].mult ~= 2 then
      bad = rem .. " cierre inválido"
    end
  end
end
check("barrido de cierres 2..170 (doubleOut)", bad == nil, bad)
-- Sin doubleOut también hay restos imposibles en 3 dardos (179 = 60+60+59
-- no existe); se valida todo cierre devuelto y los imposibles conocidos.
bad = nil
for rem = 1, 180 do
  local seq = E.checkoutHint(rem, 3, false)
  if seq then
    local sum = 0
    for i = 1, #seq do sum = sum + seq[i].points end
    if sum ~= rem or #seq > 3 then bad = rem .. " cierre inválido" end
  end
end
check("barrido de cierres 1..180 (sin doubleOut): todos válidos", bad == nil, bad)
check("sin doubleOut: 159/170/177/180 sí, 163/169/175/176/178/179 no",
      E.checkoutHint(159, 3, false) ~= nil and E.checkoutHint(170, 3, false) ~= nil
      and E.checkoutHint(177, 3, false) ~= nil and E.checkoutHint(180, 3, false) ~= nil
      and E.checkoutHint(163, 3, false) == nil and E.checkoutHint(169, 3, false) == nil
      and E.checkoutHint(175, 3, false) == nil and E.checkoutHint(176, 3, false) == nil
      and E.checkoutHint(178, 3, false) == nil and E.checkoutHint(179, 3, false) == nil)

local seqCopy = E.checkoutHint(40, 3)
seqCopy[1].num = 99
eq("checkoutHint devuelve copias (caché intacta)", hintText(40, 3), "D20")

----------------------------------------------------------------------
-- Cricket
----------------------------------------------------------------------
g = E.newGame("cricket", players(2))
ev = throw(g, { "T20" })
check("cricket: T20 cierra el 20 sin puntos",
      g.players[1].marks["20"] == 3 and ev.scored == 0 and g.players[1].closedCount == 1)
ev = throw(g, { "T20" })
check("cricket: exceso puntúa si el rival lo tiene abierto",
      ev.scored == 60 and g.players[1].points == 60 and g.players[1].marks["20"] == 3)
ev = throw(g, { "20" })
check("cricket: exceso simple puntúa 20", ev.scored == 20 and g.players[1].score == 80)
throw(g, { "T20", "MISS", "MISS" }) -- el rival cierra el 20
ev = throw(g, { "20" })
check("cricket: sin puntos si todos los rivales cerraron",
      ev.scored == 0 and g.players[1].points == 80)

g = E.newGame("cricket", players(3))
throw(g, { "T20", "MISS", "MISS", "T20", "MISS", "MISS", "MISS", "MISS", "MISS" })
ev = throw(g, { "20" })
check("cricket 3 jugadores: puntúa si queda un rival abierto", ev.scored == 20)

g = E.newGame("cricket", players(2))
throw(g, { "DBULL" })
check("cricket: bull interior = 2 marcas", g.players[1].marks["25"] == 2)
ev = throw(g, { "DBULL" })
check("cricket: exceso de bull puntúa 25",
      ev.scored == 25 and g.players[1].marks["25"] == 3)
ev = throw(g, { "T1" })
check("cricket: número fuera del cricket no hace nada",
      ev.scored == 0 and g.players[1].points == 25)

-- Cierre completo con puntos suficientes: gana en el dardo que cierra.
g = E.newGame("cricket", players(2))
throw(g, { "T20", "T19", "18", "MISS", "MISS", "MISS" })
throw(g, { "D18", "T17", "T16", "MISS", "MISS", "MISS" })
ev = throw(g, { "T15", "BULL", "DBULL" })
check("cricket: cerrar todo gana", g.finished and g.winner == 1 and ev.finished)

-- Cerrar todo pero por detrás en puntos: sigue, y gana al alcanzar.
g = E.newGame("cricket", players(2))
throw(g, { "MISS", "MISS", "MISS" })
throw(g, { "T20", "T20", "MISS" }) -- rival: 60 puntos
throw(g, { "T20", "T19", "18", "MISS", "MISS", "MISS" })
throw(g, { "D18", "T17", "T16", "MISS", "MISS", "MISS" })
throw(g, { "T15", "BULL", "DBULL", "MISS", "MISS", "MISS" })
check("cricket: todo cerrado pero por detrás no gana aún",
      not g.finished and g.players[1].closedCount == 7 and g.players[1].points == 0)
ev = throw(g, { "T19" })
check("cricket: puntuar donde el rival abre (57 < 60)",
      ev.scored == 57 and not g.finished)
ev = throw(g, { "T19" })
check("cricket: al alcanzar en puntos gana a mitad de turno",
      g.finished and g.winner == 1 and g.dartInTurn == 2)

g = E.newGame("cricket", players(1))
ev = throw(g, { "T20", "T20" })
check("cricket en solitario: el exceso puntúa", ev.scored == 60)
throw(g, { "T19", "T18", "T17", "T16", "T15", "DBULL" })
throw(g, { "BULL" })
check("cricket en solitario: cerrar todo gana", g.finished and g.winner == 1)

g = E.newGame("cricket", players(2), { maxRounds = 1 })
throw(g, { "T20", "MISS", "MISS", "19", "19", "MISS" })
check("cricket con tope: manda quien más cerró",
      g.finished and g.winner == 1)

----------------------------------------------------------------------
-- Count Up
----------------------------------------------------------------------
g = E.newGame("countup", players(2))
throw(g, { "T20", "DBULL", "BULL" })
check("countup: suma todo, bull incluido",
      g.players[1].score == 135 and g.current == 2)

g = E.newGame("countup", players(2))
throw(g, { "T20" })
local darts = 1
while not g.finished and darts < 100 do
  throw(g, { "MISS" })
  darts = darts + 1
end
check("countup: 8 rondas exactas (48 dardos con 2 jugadores)",
      g.finished and darts == 48 and g.round == 8 and g.winner == 1
      and g.players[1].score == 60)

g = E.newGame("countup", players(2), { rounds = 1 })
throw(g, { "20", "MISS", "MISS", "20", "MISS", "MISS" })
check("countup: empate al final de las rondas",
      g.finished and g.draw and g.winner == nil)

g = E.newGame("countup", players(1), { rounds = 1 })
throw(g, { "1", "2", "3" })
check("countup en solitario termina y gana",
      g.finished and g.winner == 1 and g.players[1].score == 6)

----------------------------------------------------------------------
-- Shanghai
----------------------------------------------------------------------
g = E.newGame("shanghai", players(2))
ev = throw(g, { "20" })
check("shanghai: fuera del número de la ronda no puntúa", ev.scored == 0)
throw(g, { "MISS", "T2" })
ev = throw(g, { "1", "D1", "MISS" })
check("shanghai: simple+doble sin triple no es shanghai",
      not g.finished and g.players[2].score == 3 and g.round == 2
      and g.targetNumber == 2)
ev = throw(g, { "2", "D2", "T2" })
check("shanghai: simple+doble+triple gana al instante",
      g.finished and g.winner == 1 and ev.shanghai and g.players[1].score == 12
      and g.round == 2)

g = E.newGame("shanghai", players(2))
ev = throw(g, { "T1", "1", "D1" })
check("shanghai: en cualquier orden", g.finished and ev.shanghai and g.winner == 1)

g = E.newGame("shanghai", players(2))
ev = throw(g, { "1", "D1", "T2" })
check("shanghai: el triple de otro número no completa",
      not g.finished and not ev.shanghai and g.players[1].score == 3)

g = E.newGame("shanghai", players(2), { rounds = 2 })
throw(g, { "1", "MISS", "MISS", "MISS", "MISS", "MISS" })
throw(g, { "2", "MISS", "MISS", "D2", "MISS", "MISS" })
check("shanghai: tras las rondas gana el que más suma",
      g.finished and g.winner == 2 and g.players[1].score == 3
      and g.players[2].score == 4)

g = E.newGame("shanghai", players(2))
darts = 0
while not g.finished and darts < 100 do
  throw(g, { "MISS" })
  darts = darts + 1
end
check("shanghai: 7 rondas por defecto y empate a cero",
      g.finished and darts == 42 and g.draw and g.round == 7)

----------------------------------------------------------------------
-- Reloj
----------------------------------------------------------------------
g = E.newGame("reloj", players(2))
check("reloj: empieza en el 1", g.players[1].target == 1 and g.players[1].progress == 0)
ev = throw(g, { "2" })
check("reloj: número que no toca no avanza",
      ev.scored == 0 and g.players[1].target == 1)
throw(g, { "1" })
check("reloj: simple avanza 1", g.players[1].progress == 1 and g.players[1].target == 2)
throw(g, { "D2" })
check("reloj: doble avanza 2", g.players[1].progress == 3 and g.players[1].target == 4)
throw(g, { "MISS", "MISS", "MISS" })
ev = throw(g, { "T4" })
check("reloj: triple avanza 3", ev.scored == 3 and g.players[1].progress == 6
      and g.players[1].target == 7 and g.players[1].score == 6)

g = E.newGame("reloj", players(1))
g.players[1].progress, g.players[1].target, g.players[1].score = 19, 20, 19
throw(g, { "20" })
check("reloj: del 20 al bull", not g.finished and g.players[1].target == 25
      and g.players[1].progress == 20)
ev = throw(g, { "BULL" })
check("reloj: bull exterior termina", g.finished and g.winner == 1
      and g.players[1].target == 0 and g.players[1].progress == 21)

g = E.newGame("reloj", players(1))
g.players[1].progress, g.players[1].target = 18, 19
throw(g, { "T19" })
check("reloj: triple desde el 19 termina (19-20-bull)",
      g.finished and g.players[1].progress == 21)

g = E.newGame("reloj", players(1))
g.players[1].progress, g.players[1].target = 19, 20
throw(g, { "D20" })
check("reloj: doble desde el 20 termina", g.finished)

g = E.newGame("reloj", players(1))
g.players[1].progress, g.players[1].target = 20, 25
ev = throw(g, { "20" })
check("reloj: en el bull, el 20 no vale", ev.scored == 0 and not g.finished)
throw(g, { "DBULL" })
check("reloj: bull interior termina", g.finished and g.winner == 1)

g = E.newGame("reloj", players(2), { maxRounds = 1 })
throw(g, { "1", "2", "3", "1", "MISS", "MISS" })
check("reloj con tope: gana el que más avanzó",
      g.finished and g.winner == 1)

----------------------------------------------------------------------
-- Objetivo de la IA
----------------------------------------------------------------------
g = E.newGame("501", players(2))
eq("IA 501: a T20", aiLabel(g, 1), "T20")
setRemaining(g, 1, 170)
eq("IA con 170: T20", aiLabel(g, 1), "T20")
setRemaining(g, 1, 40)
eq("IA con 40: D20", aiLabel(g, 1), "D20")
setRemaining(g, 1, 50)
eq("IA con 50: DBULL", aiLabel(g, 1), "DBULL")
setRemaining(g, 1, 32)
eq("IA con 32: D16", aiLabel(g, 1), "D16")
setRemaining(g, 1, 57)
g.dartInTurn, g.dartsLeft = 2, 1
eq("IA con 57 y 1 dardo: deja 40", aiLabel(g, 1), "17")
local _, _, aiR = E.aiTarget(g, 1)
eq("IA devuelve R=1", aiR, 1)
g = E.newGame("301", players(2), { doubleOut = false })
setRemaining(g, 1, 39)
g.dartInTurn, g.dartsLeft = 2, 1
eq("IA sin doubleOut con 39 y 1 dardo: T13", aiLabel(g, 1), "T13")

g = E.newGame("cricket", players(2))
eq("IA cricket: empieza por T20", aiLabel(g, 1), "T20")
g.players[1].marks["20"] = 3
eq("IA cricket: cerrado el 20, a T19", aiLabel(g, 1), "T19")
for _, n in ipairs({ 20, 19, 18, 17, 16, 15 }) do
  g.players[1].marks[tostring(n)] = 3
end
eq("IA cricket: solo queda el bull", aiLabel(g, 1), "DBULL")
g.players[1].marks["25"] = 3
g.players[1].points, g.players[2].points = 0, 100
eq("IA cricket: todo cerrado y por detrás, a puntuar", aiLabel(g, 1), "T20")

eq("IA countup: T20", aiLabel(E.newGame("countup", players(2)), 1), "T20")
g = E.newGame("shanghai", players(2))
g.round = 3
eq("IA shanghai ronda 3: T3", aiLabel(g, 1), "T3")
g = E.newGame("reloj", players(2))
g.players[1].progress, g.players[1].target = 6, 7
eq("IA reloj en el 7: T7", aiLabel(g, 1), "T7")
g.players[1].progress, g.players[1].target = 20, 25
eq("IA reloj en el bull: DBULL", aiLabel(g, 1), "DBULL")
check("IA con jugador inválido da error",
      not pcall(E.aiTarget, g, 99))

-- IA perfecta en solitario: countup y reloj deben terminarse solos.
g = E.newGame("countup", players(1))
darts = 0
while not g.finished and darts < 100 do
  local x, y, R = E.aiTarget(g, 1)
  g:applyDart(E.scoreAt(x, y, R))
  darts = darts + 1
end
check("IA perfecta countup: 1440 en 24 dardos",
      g.finished and darts == 24 and g.players[1].score == 1440)
g = E.newGame("reloj", players(1))
darts = 0
while not g.finished and darts < 100 do
  local x, y, R = E.aiTarget(g, 1)
  g:applyDart(E.scoreAt(x, y, R))
  darts = darts + 1
end
check("IA perfecta reloj: termina en 7 dardos",
      g.finished and darts == 7 and g.winner == 1)

----------------------------------------------------------------------
-- Formas de impacto, errores y estado serializable
----------------------------------------------------------------------
g = E.newGame("countup", players(2))
g:applyDart("T20")
g:applyDart({ num = 20, mult = 3 })
local tx, ty = E.targetFor(20, 3)
g:applyDart({ x = tx, y = ty, R = 1 })
check("applyDart acepta cadena, {num,mult} y {x,y,R}",
      g.players[1].score == 180 and g.current == 2)

g = E.newGame("countup", players(2))
local callerHit = { num = 20, mult = 3 }
g:applyDart(callerHit)
check("applyDart no muta el impacto del llamante", callerHit.points == nil)
local totalBefore, currentBefore = g.totalDarts, g.current
check("impactos inválidos devuelven nil sin tocar estado",
      g:applyDart("T25") == nil and g:applyDart({ num = 21, mult = 1 }) == nil
      and g:applyDart({ num = 20, mult = 4 }) == nil
      and g:applyDart(nil) == nil and g:applyDart(42) == nil
      and g.totalDarts == totalBefore and g.current == currentBefore)

g = E.newGame("cricket", players(2))
throw(g, { "T20", "19" })
check("historial y último evento",
      #g.history == 2 and g.history[1].label == "T20"
      and g.history[2].player == 1 and g.lastEvent.label == "19"
      and g.dartInTurn == 2 and g.dartsLeft == 1 and #g.turnDarts == 2)

-- Estado sin funciones y restaurable tras copiarlo (como al deserializar).
local function deepcopy(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for k, v in pairs(t) do out[k] = deepcopy(v) end
  return out
end
local function hasFunction(t)
  for _, v in pairs(t) do
    if type(v) == "function" then return true end
    if type(v) == "table" and hasFunction(v) then return true end
  end
  return false
end
local state = deepcopy(g)
check("estado serializable: ninguna función dentro", not hasFunction(state))
local restored = E.fromState(state)
ev = restored:applyDart("T19")
check("fromState: la partida restaurada sigue jugando",
      ev ~= nil and restored.players[1].marks["19"] == 3
      and restored.current == 2 and g.current == 1)

end -- run

local ok, err = pcall(run)
if not ok then
  failed = failed + 1
  print("FAIL error inesperado -- " .. tostring(err))
end
print(string.format("== %d PASS, %d FAIL ==", passed, failed))
os.exit(failed == 0 and 0 or 1)
