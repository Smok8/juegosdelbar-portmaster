-- Harness SOLO copia de prueba (no va en el zip): mando falso con los
-- índices raw H700 probados (A=4 B=5 Y=6 X=7 L1=8 R1=9 Select=10 Start=11).
local pad = { buttons = {}, hat = "c", axes = { 0, 0, 0, 0 } }
local fake = {}
function fake:getID() return 1 end
function fake:getName() return "RG40XX-H (fake)" end
function fake:getGUID() return "19000000010000000100000000010000" end
function fake:getButtonCount() return 17 end
function fake:getAxisCount() return 4 end
function fake:getHatCount() return 1 end
function fake:isDown(...)
  for _, i in ipairs({ ... }) do if pad.buttons[i] then return true end end
  return false
end
function fake:getHat(i) return pad.hat end
function fake:getAxis(i) return pad.axes[i] or 0 end
love.joystick.getJoysticks = function() return { fake } end

local fails, t, idx, cooldown, waitStart = 0, 0, 1, 0, 0
local function log(...) print("[harness]", ...) end
local function check(name, cond, extra)
  if cond then log("PASS", name, extra or "")
  else fails = fails + 1; log("FAIL", name, extra or "") end
end
local function shot(name)
  love.graphics.captureScreenshot(function(img)
    img:encode("png", name); log("shot", name)
  end)
end
local A, B, Y, X, START, L1, R1 = 4, 5, 6, 7, 11, 8, 9
local function tap(i)
  pad.buttons[i] = true
  love.joystickpressed(fake, i)
  pad.buttons[i] = false
  love.joystickreleased(fake, i)
end
local function st() return love.getStateForTest() end
local steps = {}
local function step(when, act) steps[#steps + 1] = { when = when, act = act } end
local function tapStep(i) step(nil, function() tap(i) end) end
local function waitStep(n) for _ = 1, n do step(nil, function() end) end end
local function menuTo(prefix)
  for _ = 1, 16 do
    step(nil, function()
      if not (st().menu or ""):find("^" .. prefix) then pad.hat = "d" end
    end)
    step(nil, function() pad.hat = "c" end)
  end
  step(nil, function()
    check("menu en " .. prefix,
      (st().menu or ""):find("^" .. prefix) ~= nil, st().menu)
  end)
end
local function colTo(col)
  for _ = 1, 8 do
    step(nil, function()
      local c = st().cursorCol
      if c < col then pad.hat = "r" elseif c > col then pad.hat = "l"
      else pad.hat = "c" end
    end)
    step(nil, function() pad.hat = "c" end)
  end
end
local function dropCol(col)
  colTo(col); tapStep(A); waitStep(4)
end

step(nil, function()
  love.filesystem.remove("partida.txt")
  love.filesystem.remove("marcador.txt")
  check("menu inicial", st().state == "menu", st().state)
  check("menu filas", st().menuCount >= 11, tostring(st().menuCount))
  shot("menu.png")
end)
menuTo("Tablero"); tapStep(R1)
step(nil, function()
  check("tema cicla", st().boardTheme == "verde", st().boardTheme)
  check("tema persistente",
    (love.filesystem.read("ajustes.txt") or ""):find("board_theme=verde", 1, true) ~= nil)
  shot("tema-verde.png")
end)
tapStep(L1)
menuTo("Fichas"); tapStep(R1)
step(nil, function()
  check("fichas azul", st().pieceStyle == "azul", st().pieceStyle)
  shot("fichas-azul.png")
end)
tapStep(L1)
menuTo("Reloj"); tapStep(R1); tapStep(R1); tapStep(R1)
step(nil, function() check("reloj 5 min", st().tc == "5", st().tc) end)
menuTo("Nivel"); tapStep(R1)
step(nil, function() check("nivel dificil", st().level == "dificil", st().level) end)
menuTo("Contra"); tapStep(A)
step(nil, function()
  check("partida IA", st().state == "game" and st().human == "r"
    and st().turn == "r", st().state)
  shot("partida.png")
end)
dropCol(4)
step(nil, function()
  check("ficha soltada", st().history >= 1, st().moves)
end)
waitStep(14)
step(nil, function()
  check("IA responde", st().history >= 2 and st().turn == "r", st().moves)
  shot("tras-ia.png")
end)
tapStep(Y)
step(nil, function() check("pista mueve cursor", st().cursorCol >= 1, st().message) end)
tapStep(X)
step(nil, function()
  check("deshacer vuelve", st().history == 0 and st().turn == "r", st().moves)
end)
tapStep(START)
step(nil, function() check("pausa", st().state == "pause", st().state); shot("pausa.png") end)
tapStep(B)
step(nil, function() check("reanuda", st().state == "game", st().state) end)
-- Guardar y continuar: salir a menu y Continuar
dropCol(4); waitStep(14)
tapStep(START); tapStep(A)
step(nil, function() check("vuelta menu", st().state == "menu", st().state) end)
menuTo("Continuar"); tapStep(A)
step(nil, function()
  check("continuar guardada", st().state == "game" and st().history >= 2, st().moves)
end)
-- 2 jugadores: rojo gana vertical col 1
tapStep(START); tapStep(A)
menuTo("Dos"); tapStep(A)
step(nil, function()
  check("2p empieza rojo", st().state == "game" and st().turn == "r", st().moves)
end)
dropCol(1); dropCol(2); dropCol(1); dropCol(2); dropCol(1); dropCol(2)
step(nil, function() shot("casi.png") end)
dropCol(1)
step(nil, function()
  check("rojo gana vertical", st().state == "over" and st().winner == "r",
    st().state .. " " .. tostring(st().winner))
  check("marcador suma", st().scoreR >= 1, tostring(st().scoreR))
  shot("victoria.png")
end)
-- Revancha: sale amarillo
tapStep(A)
step(nil, function()
  check("revancha sale amarillo", st().state == "game" and st().turn == "y"
    and st().history == 0, st().moves)
end)
tapStep(B)
step(nil, function() check("B pausa en partida", st().state == "pause", st().state) end)
tapStep(A)
step(nil, function()
  check("menu final", st().state == "menu", st().state)
  local engine = require("engine")
  local t0 = love.timer.getTime()
  local col = engine.bestMove(engine.Game.new("r"), "experto",
    function() return 0.5 end)
  log(string.format("IA experto apertura col %d en %.2fs (LuaJIT)",
    col, love.timer.getTime() - t0))
  local g = engine.fromMoves("r", "443352251")
  t0 = love.timer.getTime()
  col = engine.bestMove(g, "experto", function() return 0.5 end)
  log(string.format("IA experto medio juego col %d en %.2fs (LuaJIT)",
    col, love.timer.getTime() - t0))
  log(fails == 0 and "DONE ALL PASS" or ("DONE FAILS=" .. fails))
  love.event.quit(fails == 0 and 0 or 1)
end)

local origUpdate = love.update
love.update = function(dt)
  t = t + dt
  if cooldown > 0 then cooldown = cooldown - dt end
  local s = steps[idx]
  if s and cooldown <= 0 then
    if not s.when or s.when() then
      local ok, err = pcall(s.act)
      if not ok then fails = fails + 1; log("ERROR step", idx, err) end
      idx = idx + 1; cooldown = 0.12; waitStart = t
    elseif t - waitStart > 30 then
      fails = fails + 1; log("TIMEOUT step", idx, st().state, st().moves)
      log("DONE FAILS=" .. fails); love.event.quit(1)
    end
  end
  if t > 180 then log("DONE TIMEOUT GLOBAL"); love.event.quit(1) end
  origUpdate(dt)
end
log("harness installed, steps", #steps)
