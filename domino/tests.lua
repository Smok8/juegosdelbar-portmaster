-- Pruebas del motor y protocolo (Lua puro, sin LÖVE).
package.path = "game/?.lua;" .. package.path
local engine = require("engine")
local lan = require("lan")
local fails = 0
local function check(name, cond, extra)
  if cond then print("PASS", name, extra or "")
  else fails = fails + 1; print("FAIL", name, extra or "") end
end
local function tiles(list)
  local out = {}
  for i, s in ipairs(list) do out[i] = engine.parseTile(s) end
  return out
end

-- Mazo y reparto
local deck = engine.newDeck()
check("28 fichas", #deck == 28)
local seen, total = {}, 0
for _, t in ipairs(deck) do
  seen[engine.key(t)] = true
  total = total + engine.points(t)
end
local distinct = 0
for _ in pairs(seen) do distinct = distinct + 1 end
check("28 distintas, 168 puntos", distinct == 28 and total == 168,
  distinct .. "/" .. total)
math.randomseed(20261229)
local hands = engine.deal()
local dealt, dealtPoints = 0, 0
local dealtSeen = {}
for seat = 1, 4 do
  check("7 fichas asiento " .. seat, #hands[seat] == 7)
  for _, t in ipairs(hands[seat]) do
    dealt = dealt + 1
    dealtPoints = dealtPoints + engine.points(t)
    dealtSeen[engine.key(t)] = true
  end
end
local dealtDistinct = 0
for _ in pairs(dealtSeen) do dealtDistinct = dealtDistinct + 1 end
check("reparto completo sin repetir",
  dealt == 28 and dealtDistinct == 28 and dealtPoints == 168)
check("parejas 1+3 y 2+4",
  engine.teamOf(1) == 1 and engine.teamOf(3) == 1
  and engine.teamOf(2) == 2 and engine.teamOf(4) == 2
  and engine.partnerOf(1) == 3 and engine.partnerOf(2) == 4)

-- Salida y jugadas legales
local hand66 = tiles({ "66", "65", "10" })
local forcedMoves = engine.legalMoves(hand66, {}, { a = 6, b = 6 })
check("salida forzada doble seis",
  #forcedMoves == 1 and engine.key(forcedMoves[1].tile) == "6-6")
check("sin doble seis no hay salida forzada",
  #engine.legalMoves(tiles({ "65", "10" }), {}, { a = 6, b = 6 }) == 0)
local board = {}
engine.place(board, engine.parseTile("66"), "C")
check("extremos tras salida", engine.ends(board) == 6
  and select(2, engine.ends(board)) == 6)
local moves = engine.legalMoves(tiles({ "65", "10", "60" }), board)
check("extremos iguales: una jugada por ficha", #moves == 2, #moves)
engine.place(board, engine.parseTile("65"), "R")
check("cadena orientada", engine.boardToString(board) == "66-65",
  engine.boardToString(board))
local left, right = engine.ends(board)
check("extremos 6 y 5", left == 6 and right == 5)
moves = engine.legalMoves(tiles({ "64", "65", "54", "10" }), board)
check("ficha que encaja en ambos extremos da dos jugadas",
  #moves == 4, #moves)
engine.place(board, engine.parseTile("64"), "L")
check("colocar a la izquierda orienta",
  engine.boardToString(board) == "46-66-65",
  engine.boardToString(board))
check("ficha que no encaja rechazada",
  engine.place(board, engine.parseTile("10"), "L") == nil
  and engine.place(board, engine.parseTile("10"), "R") == nil)
check("pasar solo sin jugada",
  not engine.canPlay(tiles({ "10", "21" }), board)
  and engine.canPlay(tiles({ "44" }), board))

-- Cierre y puntuación
local closedHands = {
  tiles({ "10" }), tiles({ "33" }), tiles({ "32" }), tiles({ "31" }),
}
check("cierre detectado", engine.isClosed(closedHands, board))
local result = engine.scoreHand(closedHands, "cierre")
-- Pareja A: 1+5=6; pareja B: 3+7=10. Gana A y suma los 10 rivales.
check("cierre gana menos puntos y suma rivales",
  result.winnerTeam == 1 and result.points == 10
  and result.totals[1] == 6 and result.totals[2] == 10)
local tieHands = {
  tiles({ "21" }), tiles({ "20" }), tiles({ "30" }), tiles({ "31" }),
}
result = engine.scoreHand(tieHands, "cierre")
check("cierre empatado nadie suma",
  result.winnerTeam == nil and result.points == 0)
local dominoHands = {
  {}, tiles({ "65", "10" }), tiles({ "66" }), tiles({ "44" }),
}
result = engine.scoreHand(dominoHands, "domino", 1)
check("dominó suma solo fichas rivales",
  result.winnerTeam == 1 and result.points == 11 + 1 + 8,
  result.points)

-- Serialización
check("mano ida y vuelta",
  engine.handToString(engine.handFromString("66-65-00")) == "66-65-00")
check("mano vacía", engine.handToString({}) == "-"
  and #engine.handFromString("-") == 0)
check("cadena ida y vuelta",
  engine.boardToString(engine.boardFromString("46-66-65"))
  == "46-66-65")
check("cadena que no encaja rechazada",
  engine.boardFromString("46-55") == nil)
check("ficha inválida rechazada",
  engine.parseTile("67") == nil and engine.parseTile("6") == nil)

-- IA básica
local function ctxFor(seat, hand, boardArg, counts, voids, level)
  return { seat = seat, hand = hand, board = boardArg,
    counts = counts or { 7, 7, 7, 7 }, voids = voids or { {}, {}, {}, {} },
    level = level }
end
local move = engine.chooseMove(ctxFor(1, tiles({ "54" }), board,
  { 1, 3, 3, 3 }, nil, "dificil"))
check("IA hace dominó si puede",
  move and engine.key(move.tile) == "4-5")
move = engine.chooseMove(ctxFor(1, tiles({ "10", "21" }), board,
  nil, nil, "medio"))
check("IA pasa sin jugada", move == nil)
move = engine.chooseMove(ctxFor(1, tiles({ "66", "65" }), {},
  nil, nil, "medio"))
-- Con salida libre prefiere abrir por su palo fuerte (seises).
check("IA abre por palo fuerte",
  move and (move.tile.a == 6 or move.tile.b == 6))
local forcedCtx = ctxFor(2, tiles({ "66", "10" }), {}, nil, nil, "facil")
forcedCtx.forced = { a = 6, b = 6 }
move = engine.chooseMove(forcedCtx)
check("IA respeta salida forzada",
  move and engine.key(move.tile) == "6-6")

-- Muestreo de manos hipotéticas respetando fallos
math.randomseed(777)
local sampleCtx = ctxFor(1, tiles({ "66", "65", "64", "63", "62", "61", "60" }),
  tiles({}), { 7, 7, 7, 7 },
  { {}, { [6] = true }, {}, { [0] = true } }, "dificil")
-- Cadena vacía y mano de seises: sin ver quedan 21 fichas sin seis.
local sampled = engine.sampleHands(sampleCtx, math.random)
check("muestreo reparte las sin ver", sampled ~= nil
  and #sampled[2] == 7 and #sampled[3] == 7 and #sampled[4] == 7)
local respects = true
if sampled then
  for _, t in ipairs(sampled[2]) do
    if t.a == 6 or t.b == 6 then respects = false end
  end
  for _, t in ipairs(sampled[4]) do
    if t.a == 0 or t.b == 0 then respects = false end
  end
end
check("muestreo respeta fallos conocidos", respects)

-- Simulación de manos completas por parejas
local function playHand(levelA, levelB)
  local hs = engine.deal()
  local opener = 1
  for seat = 1, 4 do
    if engine.findTile(hs[seat], { a = 6, b = 6 }) then opener = seat end
  end
  local b, voids, turn, passes = {}, { {}, {}, {}, {} }, opener, 0
  local forced = { a = 6, b = 6 }
  for _ = 1, 80 do
    local counts = {}
    for seat = 1, 4 do counts[seat] = #hs[seat] end
    local level = engine.teamOf(turn) == 1 and levelA or levelB
    local mv = engine.chooseMove({
      seat = turn, hand = hs[turn], board = b, counts = counts,
      voids = voids, forced = forced, level = level })
    forced = nil
    if mv then
      passes = 0
      engine.removeTile(hs[turn], mv.tile)
      engine.place(b, mv.tile, mv.side)
      if #hs[turn] == 0 then
        return engine.scoreHand(hs, "domino", turn)
      end
    else
      local l, r = engine.ends(b)
      if l then voids[turn][l] = true end
      if r then voids[turn][r] = true end
      passes = passes + 1
      if passes >= 4 then return engine.scoreHand(hs, "cierre") end
    end
    turn = engine.nextSeat(turn)
  end
  error("mano sin terminar")
end

math.randomseed(20261229)
local winsA, winsB, ties, pointsA, pointsB = 0, 0, 0, 0, 0
for _ = 1, 80 do
  local r = playHand("medio", "facil")
  if r.winnerTeam == 1 then winsA = winsA + 1; pointsA = pointsA + r.points
  elseif r.winnerTeam == 2 then winsB = winsB + 1; pointsB = pointsB + r.points
  else ties = ties + 1 end
end
print(string.format(
  "simulación medio vs fácil: manos %d-%d empates %d, puntos %d-%d",
  winsA, winsB, ties, pointsA, pointsB))
check("IA media gana a fácil por parejas",
  pointsA > pointsB, pointsA .. "-" .. pointsB)

-- IA difícil: decisión y unas manos contra fácil
local t0 = os.clock()
local hardCtx = ctxFor(1, tiles({ "66", "65", "44", "32", "10", "55", "21" }),
  {}, { 7, 7, 7, 7 }, nil, "dificil")
hardCtx.forced = { a = 6, b = 6 }
move = engine.chooseMove(hardCtx)
print(string.format("IA difícil salida forzada: %.3f s", os.clock() - t0))
local midBoard = engine.boardFromString("46-66-65-55-53")
t0 = os.clock()
move = engine.chooseMove(ctxFor(1,
  tiles({ "44", "32", "10", "41", "30" }), midBoard,
  { 5, 6, 6, 6 }, { {}, { [4] = true }, {}, { [3] = true } },
  "dificil"))
print(string.format("IA difícil medio juego: %.3f s jugada %s",
  os.clock() - t0, move and engine.key(move.tile) or "pasa"))
check("IA difícil decide jugada legal", move ~= nil)

math.randomseed(4242)
winsA, winsB, ties, pointsA, pointsB = 0, 0, 0, 0, 0
t0 = os.clock()
for _ = 1, 8 do
  local r = playHand("dificil", "facil")
  if r.winnerTeam == 1 then winsA = winsA + 1; pointsA = pointsA + r.points
  elseif r.winnerTeam == 2 then winsB = winsB + 1; pointsB = pointsB + r.points
  else ties = ties + 1 end
end
print(string.format(
  "simulación difícil vs fácil: manos %d-%d empates %d, puntos %d-%d (%.2f s)",
  winsA, winsB, ties, pointsA, pointsB, os.clock() - t0))

-- Protocolo LAN
local msg = lan.decodeLine(lan.encodeHand(2, 3, false, 40, 25,
  "66-65-44-32-10-55-21"))
check("LAN hand ida y vuelta", msg.type == "hand" and msg.hand == 2
  and msg.opener == 3 and msg.forced == false
  and msg.scores[1] == 40 and msg.scores[2] == 25
  and msg.tiles == "66-65-44-32-10-55-21")
msg = lan.decodeLine(lan.encodeMove(1, 2, "65", "R"))
check("LAN move", msg.type == "move" and msg.player == 2
  and msg.tile == "65" and msg.side == "R")
msg = lan.decodeLine(lan.encodePass(3, 4))
check("LAN pass", msg.type == "pass" and msg.hand == 3
  and msg.player == 4)
msg = lan.decodeLine(lan.encodeReveal(1,
  { "-", "65-10", "66", "44" }))
check("LAN reveal", msg.type == "reveal" and #msg.hands == 4
  and msg.hands[2] == "65-10")
msg = lan.decodeLine("START you=3 target=100 seats=HHAH")
check("LAN start 4 asientos", msg.type == "start" and msg.you == 3
  and msg.seats == "HHAH" and msg.target == 100)
msg = lan.decodeLine("LOBBY players=3 ai=1 target=100")
check("LAN lobby", msg.type == "lobby" and msg.players == 3
  and msg.ai == 1)
check("LAN next/convert/leave",
  lan.decodeLine("NEXT player=2").type == "next"
  and lan.decodeLine("CONVERT player=4").player == 4
  and lan.decodeLine("LEAVE player=3").type == "leave")
check("LAN basura rechazada",
  lan.decodeLine("MOVE hand=1 player=9 tile=65 end=R") == nil
  and lan.decodeLine("MOVE hand=1 player=2 tile=67 end=R") == nil
  and lan.decodeLine("HAND hand=1 opener=1 forced=1 scores=0,0 tiles=67") == nil
  and lan.decodeLine("hola") == nil)
local ann = lan.decodeAnnounce(lan.encodeAnnounce("192.168.1.50",
  lan.TCP_PORT, 100, 2))
check("LAN anuncio", ann.ip == "192.168.1.50" and ann.players == 2
  and ann.target == 100)
check("LAN anuncio loopback rechazado",
  lan.decodeAnnounce(lan.encodeAnnounce("127.0.0.1",
    lan.TCP_PORT, 100, 1)) == nil)
check("broadcast", lan.broadcastOf("192.168.1.50") == "192.168.1.255")

print(fails == 0 and "ALL PASS" or ("FAILS=" .. fails))
os.exit(fails == 0 and 0 or 1)
