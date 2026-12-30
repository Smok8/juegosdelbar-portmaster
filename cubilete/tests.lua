-- Pruebas del motor y protocolo (Lua puro, sin LÖVE).
package.path = "game/?.lua;" .. package.path
local engine = require("engine")
local lan = require("lan")
local fails = 0
local function check(name, cond, extra)
  if cond then print("PASS", name, extra or "")
  else fails = fails + 1; print("FAIL", name, extra or "") end
end
local function ev(s) return engine.evaluate(engine.diceFromString(s)) end

-- Categorías y nombres (6=As 5=K 4=Q 3=J 2=roja 1=negra)
check("repóker ases", ev("66666").category == 7
  and ev("66666").detail == "Repóker de ases", ev("66666").detail)
check("póker reyes", ev("55551").category == 6, ev("55551").detail)
check("full", ev("55566").category == 5
  and ev("55566").detail == "Full de reyes y ases", ev("55566").detail)
check("escalera mayor", ev("65432").category == 4
  and ev("65432").detail:find("mayor") ~= nil, ev("65432").detail)
check("escalera menor", ev("54321").category == 4
  and ev("54321").detail:find("menor") ~= nil, ev("54321").detail)
check("trío", ev("44461").category == 3, ev("44461").detail)
check("doble pareja", ev("55441").category == 2, ev("55441").detail)
check("pareja", ev("55641").category == 1, ev("55641").detail)
check("nada as alto", ev("65431").category == 0, ev("65431").detail)
check("roja y negra no escalera con hueco", ev("65421").category == 0)

-- Jerarquía completa
local ladder = { "65431", "11643", "11226", "11164", "54321", "11122",
  "11116", "11111" }
local ordered = true
for i = 2, #ladder do
  if ev(ladder[i]).score <= ev(ladder[i - 1]).score then ordered = false end
end
check("jerarquía nada<pareja<doble<trío<escalera<full<póker<repóker", ordered)
check("full gana a escalera", ev("11122").score > ev("65432").score)

-- Desempates
check("pareja alta gana", ev("55641").score > ev("44651").score)
check("pareja igual, kicker", ev("55632").score > ev("55432").score)
check("doble pareja alta", ev("66551").score > ev("66441").score)
check("doble pareja kicker", ev("66552").score > ev("66551").score)
check("trío alto", ev("66621").score > ev("55561").score)
check("full trío manda", ev("66611").score > ev("55566").score)
check("full pareja desempata", ev("66655").score > ev("66644").score)
check("póker alto", ev("66661").score > ev("55556").score)
check("póker quinto dado", ev("66665").score > ev("66664").score)
check("escalera mayor gana a menor", ev("65432").score > ev("54321").score)
check("repóker alto", ev("66666").score > ev("55555").score)
check("empate exacto", engine.compare({ 6, 6, 5, 4, 1 },
  { 5, 6, 4, 6, 1 }) == 0)
check("orden no importa", ev("16546").score == ev("66541").score)

-- Tirada y apartados
local queue = { 6, 6, 6 }
local rolled = engine.roll({ 5, 5, 1, 2, 3 },
  { true, true, false, false, false },
  function() return table.remove(queue, 1) end)
check("relanza solo no apartados",
  engine.diceToString(rolled) == "55666", engine.diceToString(rolled))
check("held ida y vuelta",
  engine.heldToString(engine.heldFromString("10100")) == "10100")
check("dados inválidos", engine.diceFromString("66667") == nil
  and engine.diceFromString("6666") == nil)

-- IA
local function rngFixed() return 0.5 end
local held, stand = engine.chooseHold({ 6, 6, 6, 6, 1 }, 1, "dificil", nil,
  rngFixed)
check("IA difícil persigue repóker",
  held[1] and held[2] and held[3] and held[4] and not held[5]
  and not stand)
held, stand = engine.chooseHold({ 6, 6, 6, 6, 6 }, 2, "dificil", nil, rngFixed)
check("IA se planta con repóker de ases", stand)
held, stand = engine.chooseHold({ 5, 5, 5, 6, 6 }, 1, "dificil",
  ev("54321").score, rngFixed)
check("IA se planta si ya gana al objetivo", stand)
held, stand = engine.chooseHold({ 6, 5, 4, 3, 1 }, 1, "dificil",
  ev("54321").score, rngFixed)
check("IA busca escalera mayor si hace falta batir escalera",
  held[1] and held[2] and held[3] and held[4] and not held[5]
  and not stand)
held, stand = engine.chooseHold({ 6, 6, 1, 2, 3 }, 2, "medio", nil, rngFixed)
check("IA media aparta pareja de ases", held[1] and held[2] and not stand)
-- Simulación: difícil contra fácil, 300 rondas con semilla fija.
math.randomseed(20261229)
local function playTurn(level)
  local dice = engine.roll(nil, nil)
  for rollsLeft = 2, 0, -1 do
    local h, s = engine.chooseHold(dice, rollsLeft, level, nil)
    if s or rollsLeft == 0 then break end
    dice = engine.roll(dice, h)
  end
  return engine.evaluate(dice).score
end
local wins, losses, draws = 0, 0, 0
for _ = 1, 300 do
  local a, b = playTurn("dificil"), playTurn("facil")
  if a > b then wins = wins + 1
  elseif a < b then losses = losses + 1
  else draws = draws + 1 end
end
print(string.format("simulación difícil vs fácil: %d-%d empates %d",
  wins, losses, draws))
check("IA difícil gana claramente a fácil", wins > losses * 1.25,
  wins .. "-" .. losses)
local t0 = os.clock()
engine.chooseHold({ 6, 6, 5, 4, 1 }, 2, "dificil", nil, rngFixed)
print(string.format("IA difícil decisión: %.3f s", os.clock() - t0))

-- Protocolo LAN
local msg = lan.decodeLine(lan.encodeRoll(2, 3, 2, "66543", "11000"))
check("LAN roll ida y vuelta", msg.type == "roll" and msg.round == 2
  and msg.player == 3 and msg.n == 2 and msg.dice == "66543"
  and msg.held == "11000")
msg = lan.decodeLine(lan.encodeStand(1, 4, "66666"))
check("LAN stand", msg.type == "stand" and msg.player == 4)
msg = lan.decodeLine("START you=3 target=5 starter=1 seats=HHA")
check("LAN start 3 asientos", msg.type == "start" and msg.you == 3
  and msg.seats == "HHA")
msg = lan.decodeLine("LOBBY players=3 ai=1 target=7")
check("LAN lobby", msg.type == "lobby" and msg.players == 3 and msg.ai == 1)
check("LAN next/resign", lan.decodeLine("NEXT player=2").type == "next"
  and lan.decodeLine("RESIGN player=4").player == 4)
check("LAN basura rechazada", lan.decodeLine("ROLL round=1 player=9 n=1 dice=66666 held=00000") == nil
  and lan.decodeLine("hola") == nil)
local ann = lan.decodeAnnounce(lan.encodeAnnounce("192.168.1.50",
  lan.TCP_PORT, 5, 2))
check("LAN anuncio", ann.ip == "192.168.1.50" and ann.players == 2)
check("LAN anuncio loopback rechazado",
  lan.decodeAnnounce(lan.encodeAnnounce("127.0.0.1", lan.TCP_PORT, 5, 1)) == nil)
check("broadcast", lan.broadcastOf("192.168.1.50") == "192.168.1.255")

print(fails == 0 and "ALL PASS" or ("FAILS=" .. fails))
os.exit(fails == 0 and 0 or 1)
