-- Pruebas de motor e IA (lua a secas): lua tests.lua
package.path = "game/?.lua;" .. package.path
local engine = require("engine")
local lan = require("lan")
local fails = 0
local function check(name, cond, extra)
  if cond then print("PASS", name, extra or "")
  else fails = fails + 1; print("FAIL", name, extra or "") end
end
math.randomseed(20261230)

-- Colocación: límites, solape y no tocarse ni en diagonal.
local ships = {}
check("coloca portaaviones", engine.place(ships, 1, 1, 1, true))
check("no solapa", not engine.place(ships, 2, 3, 1, true))
check("no toca en diagonal", not engine.place(ships, 2, 6, 2, true))
check("no toca pegado", not engine.place(ships, 2, 1, 2, true))
check("separado sí", engine.place(ships, 2, 1, 3, true))
check("fuera no", not engine.canPlace({}, 8, 1, 5, true))
check("vertical sí", engine.canPlace({}, 10, 6, 5, false))

-- Flota aleatoria válida y codificación ida/vuelta.
for trial = 1, 50 do
  local fleet = engine.randomFleet()
  assert(engine.fleetComplete(fleet))
  local code = engine.encodeFleet(fleet)
  local back = engine.decodeFleet(code)
  assert(back and engine.encodeFleet(back) == code)
end
check("50 flotas aleatorias válidas y codificables", true)
check("flota inválida rechazada",
  engine.decodeFleet("1,1,h;1,2,h;1,5,h;1,7,h;1,9,h") == nil)
check("flota corta rechazada", engine.decodeFleet("1,1,h") == nil)

-- Disparos: agua, tocado, hundido, ganador, repetir inválido.
local fleet = engine.decodeFleet("1,1,h;1,3,h;1,5,h;1,7,h;1,9,h")
local shots = {}
check("agua", engine.shoot(fleet, shots, 10, 10) == "miss")
check("repetir inválido", engine.shoot(fleet, shots, 10, 10) == nil)
check("tocado", engine.shoot(fleet, shots, 1, 9) == "hit")
local r, idx, cells, winner = engine.shoot(fleet, shots, 2, 9)
check("hundido patrullero", r == "sunk" and idx == 5 and #cells == 2
  and not winner)
check("casillas hundidas marcadas",
  shots["1,9"] == "sunk" and shots["2,9"] == "sunk")
for y = 1, 7, 2 do
  local len = fleet[(y + 1) / 2].len
  for x = 1, len do r, idx, cells, winner = engine.shoot(fleet, shots, x, y) end
end
check("ganador al hundir todo", winner == true)
check("quedan longitudes", #engine.remainingLengths(fleet) == 0)

-- Codificación de disparos ida/vuelta.
local code = engine.encodeShots(shots)
check("disparos codificables", #code == 100
  and engine.encodeShots(engine.decodeShots(code)) == code)
local fleet2 = engine.decodeFleet("1,1,h;1,3,h;1,5,h;1,7,h;1,9,h")
engine.applyShotsToFleet(fleet2, engine.decodeShots(code))
check("hits reconstruidos", fleet2[1].hits == 5 and fleet2[5].hits == 2)

-- IA: nunca repite, persigue tocados, densidad razonable.
local function simulate(level, games)
  local total = 0
  for _ = 1, games do
    local f = engine.randomFleet()
    local s, n = {}, 0
    while true do
      local x, y = engine.chooseShot(level, s,
        engine.remainingLengths(f))
      assert(x and not s[engine.key(x, y)], "IA repite disparo")
      n = n + 1
      local _, _, _, win = engine.shoot(f, s, x, y)
      if win then break end
      assert(n <= 100)
    end
    total = total + n
  end
  return total / games
end
local avgFacil = simulate("facil", 60)
local avgMedio = simulate("medio", 60)
local avgDificil = simulate("dificil", 60)
print(string.format("disparos medios: fácil %.1f medio %.1f difícil %.1f",
  avgFacil, avgMedio, avgDificil))
check("medio mejor que fácil", avgMedio < avgFacil - 5)
check("difícil mejor que medio", avgDificil < avgMedio)
check("difícil eficiente (<55)", avgDificil < 55)

-- Con un tocado, medio y difícil disparan alrededor.
local s2 = { ["5,5"] = "hit" }
for _, level in ipairs({ "medio", "dificil" }) do
  local ok = true
  for _ = 1, 30 do
    local x, y = engine.chooseShot(level, s2, { 5, 4, 3, 3, 2 })
    if math.abs(x - 5) + math.abs(y - 5) ~= 1 then ok = false end
  end
  check(level .. " persigue el tocado", ok)
end
-- Con línea de dos tocados, difícil prolonga.
local s3 = { ["5,5"] = "hit", ["6,5"] = "hit" }
local okLine = true
for _ = 1, 30 do
  local x, y = engine.chooseShot("dificil", s3, { 5, 4, 3, 3, 2 })
  if not ((x == 4 and y == 5) or (x == 7 and y == 5)) then okLine = false end
end
check("difícil prolonga la línea", okLine)

-- Protocolo LAN.
check("announce", lan.decodeAnnounce(
  lan.encodeAnnounce("192.168.1.50", 24294, 1)).ip == "192.168.1.50")
check("announce loopback rechazado",
  lan.decodeAnnounce("BARCOS1 ip=127.0.0.1 port=24294 players=1") == nil)
check("fleet línea", lan.decodeLine(
  "FLEET player=2 fleet=1,1,h;1,3,h;1,5,h;1,7,h;1,9,h").type == "fleet")
check("shot línea", lan.decodeLine("SHOT player=2 x=10 y=3").x == 10)
check("shot fuera rechazado", lan.decodeLine("SHOT player=2 x=11 y=3") == nil)
local res = lan.decodeLine("RESULT shooter=1 x=2 y=9 result=sunk ship=5 "
  .. "cells=1,9;2,9 winner=0 next=1")
check("result hundido", res and res.result == "sunk" and #res.cells == 2
  and res.cells[2].x == 2)
check("result agua", lan.decodeLine("RESULT shooter=2 x=5 y=5 "
  .. "result=miss ship=0 cells=- winner=0 next=1").cells[1] == nil)
check("línea basura", lan.decodeLine("HOLA QUE TAL") == nil)

print(fails == 0 and "ALL PASS" or ("FAILS=" .. fails))
os.exit(fails == 0 and 0 or 1)
