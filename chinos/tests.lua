-- Pruebas del motor y la IA de Los chinos (Lua puro).
package.path = "game/?.lua;" .. package.path
local engine = require("engine")
local lan = require("lan")
local fails = 0
local function check(name, cond, extra)
  if cond then print("PASS", name, extra or "")
  else fails = fails + 1; print("FAIL", name, extra or "") end
end

-- Reglas básicas
check("maxHide normal", engine.maxHide("manos5", 3) == 3)
check("maxHide retirar con 1", engine.maxHide("retirar", 1) == 1)
check("maxHide retirar con 0", engine.maxHide("retirar", 0) == 0)
local order = engine.callOrder({ 1, 2, 3, 4 }, 3)
check("orden de cantada", table.concat(order, ",") == "3,4,1,2")
local winner, total = engine.handWinner(
  { 2, 1, 0, 3 }, { 5, 6, 4, 7 }, { 1, 2, 3, 4 })
check("gana quien acierta", winner == 2 and total == 6)
local none = engine.handWinner({ 0, 0 }, { 1, 2 }, { 1, 2 })
check("nadie acierta", none == nil)
check("cantada repetida inválida",
  not engine.validCall(4, { [4] = true }, 12))
check("cantada fuera de rango",
  not engine.validCall(13, {}, 12) and not engine.validCall(-1, {}, 12))

-- Distribuciones
local dist, maxSum = engine.othersDist(nil, 1, { 1, 2, 3 },
  { 3, 3, 3 }, "medio")
local sum = 0
for _, p in pairs(dist) do sum = sum + p end
check("distribución suma 1", math.abs(sum - 1) < 1e-9 and maxSum == 6)
check("centro más probable que extremos", dist[3] > dist[0]
  and dist[3] > dist[6])

-- Memoria: si un rival siempre esconde 3, la IA lo aprende.
local mem = engine.newMemory()
for _ = 1, 12 do engine.observe(mem, 2, 3, 7) end
local learned = engine.hideDist(mem, 2, 3, "dificil")
check("memoria aprende puño", learned[3] > 0.6,
  string.format("%.2f", learned[3]))

-- La IA difícil canta el total seguro cuando el rival es predecible.
math.randomseed(42)
local rng = function() return math.random() end
local sure = 0
for _ = 1, 50 do
  local call = engine.chooseCall({ seat = 1, hidden = 1,
    active = { 1, 2 }, maxes = { 3, 3 }, taken = {}, calls = {},
    level = "dificil", memory = mem, rng = rng })
  if call == 4 then sure = sure + 1 end
end
check("difícil aprovecha rival predecible", sure >= 40, sure .. "/50")

-- Simulación: difícil contra fácil a 5 manos, muchas partidas.
local function simulate(levelA, levelB, matches)
  local winsA, winsB = 0, 0
  for _ = 1, matches do
    local memA, memB = engine.newMemory(), engine.newMemory()
    local scoreA, scoreB, starter = 0, 0, 1
    while scoreA < 5 and scoreB < 5 do
      local active = { 1, 2 }
      local maxes = { 3, 3 }
      local ord = engine.callOrder(active, starter)
      local pos = {}
      for i, s in ipairs(ord) do pos[s] = i end
      local hidden = {}
      hidden[1] = engine.chooseHidden({ seat = 1, active = active,
        maxes = maxes, level = levelA, memory = memA,
        position = pos[1], rng = rng })
      hidden[2] = engine.chooseHidden({ seat = 2, active = active,
        maxes = maxes, level = levelB, memory = memB,
        position = pos[2], rng = rng })
      local calls, taken = {}, {}
      for _, s in ipairs(ord) do
        local level = s == 1 and levelA or levelB
        local memory = s == 1 and memA or memB
        calls[s] = engine.chooseCall({ seat = s, hidden = hidden[s],
          active = active, maxes = maxes, taken = taken,
          calls = calls, level = level, memory = memory, rng = rng })
        taken[calls[s]] = true
      end
      local w = engine.handWinner(hidden, calls, active)
      if w == 1 then scoreA = scoreA + 1
      elseif w == 2 then scoreB = scoreB + 1 end
      engine.observe(memA, 2, hidden[2], calls[2])
      engine.observe(memB, 1, hidden[1], calls[1])
      starter = starter == 1 and 2 or 1
    end
    if scoreA > scoreB then winsA = winsA + 1 else winsB = winsB + 1 end
  end
  return winsA, winsB
end
local dWins, fWins = simulate("dificil", "facil", 300)
check("difícil gana a fácil", dWins > fWins,
  dWins .. "-" .. fWins)
local mWins, f2Wins = simulate("medio", "facil", 300)
check("medio gana a fácil", mWins > f2Wins, mWins .. "-" .. f2Wins)

-- Mesa de 4: nadie repite cantada y siempre hay total válido.
local ok4 = true
for _ = 1, 200 do
  local active, maxes = { 1, 2, 3, 4 }, { 3, 3, 3, 3 }
  local hidden, calls, taken = {}, {}, {}
  for _, s in ipairs(active) do
    hidden[s] = engine.chooseHidden({ seat = s, active = active,
      maxes = maxes, level = "dificil", memory = engine.newMemory(),
      position = s, rng = rng })
  end
  for _, s in ipairs(active) do
    calls[s] = engine.chooseCall({ seat = s, hidden = hidden[s],
      active = active, maxes = maxes, taken = taken, calls = calls,
      level = "dificil", memory = engine.newMemory(), rng = rng })
    if taken[calls[s]] or calls[s] < 0 or calls[s] > 12 then ok4 = false end
    taken[calls[s]] = true
  end
end
check("mesa de 4 sin cantadas repetidas", ok4)

-- Protocolo LAN
local hide = lan.decodeLine("HIDE hand=2 player=3 coins=2")
check("lan hide", hide and hide.type == "hide" and hide.coins == 2)
local call = lan.decodeLine("CALL hand=2 player=3 call=11")
check("lan call", call and call.call == 11)
local reveal = lan.decodeLine(
  "REVEAL hand=2 hidden=210- calls=4,5,-,6 winner=1")
check("lan reveal", reveal and reveal.hidden == "210-"
  and reveal.calls[2] == 5 and reveal.winner == 1)
local start = lan.decodeLine("START you=2 mode=retirar starter=1 seats=HHA")
check("lan start", start and start.you == 2 and start.mode == "retirar")
check("lan basura rechazada", lan.decodeLine("HIDE hand=x") == nil
  and lan.decodeLine("CALL hand=1 player=9 call=3") == nil)
local ann = lan.decodeAnnounce(lan.encodeAnnounce(
  "192.168.1.50", lan.TCP_PORT, "manos2", 2))
check("lan anuncio", ann and ann.ip == "192.168.1.50"
  and ann.mode == "manos2")
check("lan anuncio loopback rechazado",
  lan.decodeAnnounce(lan.encodeAnnounce("127.0.0.1", 1, "manos2", 1))
    == nil)

print(fails == 0 and "ALL PASS" or ("FAILS=" .. fails))
os.exit(fails == 0 and 0 or 1)
