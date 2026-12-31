-- Harness SOLO copia de prueba (no va en el zip): se añade al final
-- de una copia de main.lua para capturar el marcador de los seis
-- modos con 1-4 jugadores y valores exigentes (puntuaciones de
-- 3-4 cifras, marcas de Cricket en todos los estados).
io.stdout:setvbuf("no")
local scenarios = {}
local function add(mode, n)
  scenarios[#scenarios + 1] = { mode = mode, n = n }
end
for _, mode in ipairs({ "301", "501", "cricket", "countup",
    "shanghai", "reloj" }) do
  for n = 1, 4 do add(mode, n) end
end
local SCORES = {
  ["301"] = { 301, 87, 170, 2 },
  ["501"] = { 501, 432, 170, 40 },
  cricket = { 120, 95, 0, 210 },
  countup = { 1440, 987, 100, 0 },
  shanghai = { 999, 1234, 56, 0 },
  reloj = { 21, 20, 9, 0 },
}
local MARKS = {
  { 3, 2, 1, 0, 3, 2, 1 },
  { 0, 3, 2, 1, 0, 3, 2 },
  { 1, 0, 3, 2, 1, 0, 3 },
  { 2, 1, 0, 3, 2, 1, 0 },
}
local function setup(sc)
  opts.mode = sc.mode
  opts.sound = false
  local kinds = {}
  for i = 1, sc.n do kinds[i] = i == 1 and "human" or "ai" end
  players = {}
  for i, k in ipairs(kinds) do players[i] = { kind = k, seat = i } end
  game = E.newGame(sc.mode, players, { doubleOut = true })
  game.round = sc.mode == "countup" and 8
    or sc.mode == "shanghai" and 7 or 3
  if sc.mode == "shanghai" then game.targetNumber = 20 end
  for i, p in ipairs(game.players) do
    p.score = SCORES[sc.mode][i]
    p.points = SCORES[sc.mode][i]
    p.remaining = SCORES[sc.mode][i]
    p.progress = SCORES[sc.mode][i]
    p.target = ({ 25, 20, 10, 1 })[i]
    p.dartsThrown = 24
    p.turnsPlayed = 8
    for j, num in ipairs(E.CRICKET) do
      p.marks[tostring(num)] = MARKS[i][j]
    end
  end
  turnDarts = {
    { x = 0, y = -0.575, label = "T20", points = 60, seat = 1 },
    { x = 0.1, y = 0.2, label = "DBULL", points = 50, seat = 1 },
    { x = -0.3, y = 0.4, label = "MISS", points = 0, seat = 1 },
  }
  state = "game"; phase = "aim"; bannerT = 0
  message = "Jugador 1 a tirar"
  hint = sc.mode == "cricket"
      and "Cierra 20-15 y bull; los excesos puntúan"
    or sc.mode == "countup" and "A sumar: triple 20 es lo gordo"
    or sc.mode == "shanghai" and "Esta ronda puntúa el 20"
    or sc.mode == "reloj" and "Te toca el bull"
    or "Cierre: T20 T20 Bull"
  -- Comprobaciones de anchura del panel (468..626).
  local ok = true
  for i, p in ipairs(players) do
    local score = scoreText(i)
    local name = playerName(i)
    if fonts.small:getWidth(name)
        > 618 - 504 - fonts.mid:getWidth(score) - 6 then
      name = (p.kind == "ai" and "IA " or "J") .. p.seat
    end
    if 504 + fonts.small:getWidth(name) + 6
        + fonts.mid:getWidth(score) > 618 then ok = false end
    if fonts.mid:getWidth(score) > 78 then ok = false end
  end
  if fonts.tiny:getWidth("20://") > 36 then ok = false end
  print("[panel]", sc.mode, sc.n, ok and "PASS" or "FAIL")
  return ok
end
local idx, frame, fails = 1, 0, 0
local origUpdate = love.update
love.update = function(dt)
  origUpdate(dt)
  frame = frame + 1
  if frame == 2 then
    if not setup(scenarios[idx]) then fails = fails + 1 end
  elseif frame == 5 then
    local sc = scenarios[idx]
    local name = "panel-" .. sc.mode .. "-" .. sc.n .. ".png"
    love.graphics.captureScreenshot(function(img)
      img:encode("png", name)
      print("[panel] shot", name)
    end)
  elseif frame >= 8 then
    idx = idx + 1; frame = 0
    if idx > #scenarios then
      print("[panel]", fails == 0 and "DONE ALL PASS"
        or ("DONE FAILS=" .. fails))
      love.event.quit(fails == 0 and 0 or 1)
    end
  end
end
