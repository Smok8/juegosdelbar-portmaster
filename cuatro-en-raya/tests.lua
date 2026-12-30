-- Tests puros (lua5.1 tests.lua desde game/ o con LUA_PATH).
package.path = "game/?.lua;" .. package.path
local engine = require("engine")
local lan = require("lan")
local fails = 0
local function check(name, cond, extra)
  if cond then print("PASS", name, extra or "")
  else fails = fails + 1; print("FAIL", name, extra or "") end
end
local function play(str, starter)
  return engine.fromMoves(starter or "r", str)
end
-- Gravedad y turno
local g = play("44")
check("gravedad apila", g.cells[4][1] == "r" and g.cells[4][2] == "y")
check("turno alterna", g:turn() == "r")
check("columna llena ilegal", play("111111"):drop(1) == nil)
check("fuera de rango ilegal", play(""):drop(8) == nil)
-- Victorias en 4 direcciones
check("vertical", play("1212121").winner == "r")
check("horizontal", play("1526374").winner == "r")
check("diagonal sube", play("12234334544").winner == "r")
check("diagonal baja", play("76655454544").winner == "r")
check("linea 4 fichas", #(play("1212121").winLine) == 4)
check("sin ganador antes", play("121212").winner == nil)
check("no se juega tras ganar", play("1212121"):drop(3) == nil)
-- Empate: patrón sin 4 en raya llenando el tablero
local drawMoves = "111111222222533333344444455555666667777776"
local gd = play(drawMoves)
check("empate tablero lleno", gd ~= nil and gd:status().draw == true,
  gd and gd:serialize())
-- Deshacer y serializar
local g2 = play("4435")
check("serializa", g2:serialize() == "4435")
g2:undo(); check("deshacer", g2:serialize() == "443" and g2:turn() == "y")
local g3 = play("1212121"); g3:undo()
check("deshacer quita ganador", g3.winner == nil and g3:turn() == "r")
check("fromMoves ilegal nil", play("1111111") == nil)
-- IA: gana ya, bloquea, centro en apertura difícil
local function best(str, level)
  return engine.bestMove(play(str), level, function() return 0.99 end)
end
check("IA gana ya", best("121212", "facil") == 1)
check("IA bloquea vertical", best("212131", "medio") == 1)
check("IA bloquea horizontal", best("152637", "dificil") == 4)
local t0 = os.clock()
local opening = best("", "experto")
check("IA experto apertura centro", opening == 4, tostring(opening))
print(string.format("experto apertura %.2fs", os.clock() - t0))
t0 = os.clock()
local mid = best("443352251", "experto")
print(string.format("experto medio juego col %s %.2fs",
  tostring(mid), os.clock() - t0))
check("IA medio legal", mid ~= nil and mid >= 1 and mid <= 7)
-- IA difícil no pierde contra fácil en partida completa (fácil sale)
local game = engine.Game.new("r")
local rngState = 42
local function rng()
  rngState = (rngState * 1103515245 + 12345) % 2147483648
  return rngState / 2147483648
end
while not game:status().over do
  local level = game:turn() == "r" and "facil" or "dificil"
  game:drop(engine.bestMove(game, level, rng))
end
check("dificil no pierde vs facil", game.winner ~= "r",
  "ganador=" .. tostring(game.winner) .. " " .. game:serialize())
-- LAN protocolo
local ann = lan.decodeAnnounce(
  lan.encodeAnnounce("192.168.1.50", 24254, "3", "y"))
check("anuncio LAN", ann and ann.ip == "192.168.1.50" and ann.tc == "3"
  and ann.hostColor == "y")
check("anuncio loopback rechazado",
  lan.decodeAnnounce(lan.encodeAnnounce("127.0.1.1", 24254, "sin", "r")) == nil)
local mv = lan.decodeLine(lan.encodeMove(4, 123.4, 98.7))
check("MOVE LAN", mv and mv.col == 4 and mv.clockR == 123.4)
check("MOVE columna mala", lan.decodeLine("MOVE 9 0 0") == nil)
local st = lan.decodeLine("START color=y tc=5 starter=r")
check("START LAN", st and st.color == "y" and st.tc == "5"
  and st.starter == "r")
check("REMATCH LAN", lan.decodeLine("REMATCH").type == "rematch")
check("basura LAN nil", lan.decodeLine("HOLA QUE TAL") == nil)
print(fails == 0 and "DONE ALL PASS" or ("DONE FAILS=" .. fails))
os.exit(fails == 0 and 0 or 1)
