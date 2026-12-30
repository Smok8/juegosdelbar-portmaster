-- Harness SOLO copia de prueba (no va en el zip): mando falso con los
-- índices raw H700 probados (A=4 B=5 Y=6 X=7 L1=8 R1=9 Select=10 Start=11).
io.stdout:setvbuf("no")
love.filesystem.write("ajustes.txt", "sound=0\n")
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
  if os.getenv("CUBILETE_NOSHOT") then return end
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
  step(nil, function()
    local labels, sel = st().menuLabels, st().menuSel
    local target = nil
    for i, label in ipairs(labels) do
      if label:find("^" .. prefix) then target = i; break end
    end
    if target then
      local dist = (target - sel) % #labels
      for _ = 1, dist do love.keypressed("down") end
    end
  end)
end
local function cursorTo(col)
  step(nil, function()
    while st().cursor < col do love.keypressed("right") end
    while st().cursor > col do love.keypressed("left") end
  end)
end
-- Asientos de la prueba: 1 humano, 2 IA, 3 humano, 4 IA.
local function humanTurn()
  local s = st()
  return s.state == "game" and s.phase == "turn"
    and (s.turn == 1 or s.turn == 3)
end
local function autoHuman(n)
  for _ = 1, n do
    step(function()
      return humanTurn() or st().state == "roundover"
        or st().state == "matchover"
    end, function()
      if humanTurn() then
        if st().rolls == 0 then tap(X) else tap(Y) end
      end
    end)
  end
end

step(nil, function()
  love.filesystem.remove("partida.txt")
  love.filesystem.remove("marcador.txt")
  check("menu inicial", st().state == "menu", st().state)
  check("menu filas", st().menuCount >= 14, tostring(st().menuCount))
  shot("menu.png")
end)
menuTo("Asiento 3"); tapStep(R1)
step(nil, function()
  check("asiento 3 humano", st().seats:find("human,ai,human") ~= nil, st().seats)
end)
menuTo("Asiento 4"); tapStep(R1); tapStep(R1)
step(nil, function()
  check("mesa de 4 mezcla humano/IA",
    st().seats == "human,ai,human,ai", st().seats)
end)
menuTo("Rondas"); tapStep(L1)
step(nil, function() check("partida a 3 rondas", st().target == 3) end)
menuTo("Tapete"); tapStep(R1)
step(nil, function()
  check("tema cicla y persiste", st().theme == "rojo"
    and (love.filesystem.read("ajustes.txt") or "")
      :find("theme=rojo", 1, true) ~= nil, st().theme)
end)
menuTo("Dados"); tapStep(R1)
step(nil, function() check("estilo dados", st().diceStyle == "marfil") end)
menuTo("Jugar")
step(nil, function()
  local queue = { "66654", "66" }
  for _ = 1, 30 do queue[#queue + 1] = "65432" end
  love.setDiceQueueForTest(queue)
end)
tapStep(A)
step(function() return st().state == "game" end, function()
  check("partida 4 jugadores", st().players == 4 and st().turn == 1,
    st().message)
  shot("mesa-inicio.png")
end)
tapStep(X) -- primera tirada: trío de ases
step(nil, function() shot("animacion-cubilete.png") end)
step(function()
  return st().phase == "turn" and st().rolls == 1
end, function()
  check("primera tirada", st().dice == "66654", st().dice)
end)
cursorTo(1); tapStep(A); cursorTo(2); tapStep(A); cursorTo(3); tapStep(A)
step(nil, function()
  check("tres ases apartados", st().held == "11100", st().held)
  shot("apartados.png")
end)
tapStep(X) -- relanza dos: repóker
step(function()
  return st().phase == "turn" and st().rolls == 2
end, function()
  check("repóker tras apartar", st().dice == "66666", st().dice)
  shot("repoker.png")
end)
tapStep(Y) -- plantarse
autoHuman(8)
step(function() return st().state == "roundover" end, function()
  check("ronda 1 para el repóker", st().roundWinner == 1
    and st().scores[1] == 1, st().message)
  check("cuatro jugadas cerradas",
    st().finals[1] ~= "" and st().finals[2] ~= ""
    and st().finals[3] ~= "" and st().finals[4] ~= "")
  shot("fin-ronda.png")
end)
tapStep(A) -- ronda 2, abre la IA del asiento 2
step(function()
  return st().state == "game" and st().round == 2
end, function()
  check("ronda 2 abre asiento 2", st().starter == 2, st().message)
end)
autoHuman(10)
step(function() return st().state == "roundover" end, function()
  check("ronda 2 cerrada", st().round == 2, st().message)
end)
tapStep(A) -- ronda 3
step(function()
  return st().state == "game" and st().round == 3
end, function()
  check("ronda 3 en juego", true, st().message)
end)
-- Pausa y guardar/continuar en pleno turno humano si llega; si no,
-- se espera al siguiente turno humano con autoHuman parcial.
autoHuman(2)
step(function() return humanTurn() end, function()
  tap(START)
  check("pausa", st().state == "pause", st().state)
  shot("pausa.png")
end)
tapStep(B)
step(nil, function() check("reanuda", st().state == "game") end)
step(function() return humanTurn() end, function() tap(START) end)
tapStep(A) -- salir al menú, partida guardada
step(nil, function()
  check("vuelve al menú", st().state == "menu", st().state)
  check("partida guardada",
    love.filesystem.read("partida.txt") ~= nil)
end)
menuTo("Continuar"); tapStep(A)
step(function() return st().state == "game" end, function()
  check("continuar recupera ronda 3 y marcador",
    st().round == 3 and st().scores[1] >= 1, st().message)
  shot("continuar.png")
end)
autoHuman(16)
step(function()
  return st().state == "roundover" or st().state == "matchover"
end, function()
  check("ronda 3 cerrada", true, st().message)
  shot("fin-ronda-3.png")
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
      idx = idx + 1; cooldown = 0.05; waitStart = t
    elseif t - waitStart > 45 then
      fails = fails + 1
      log("TIMEOUT step", idx, st().state, st().phase, st().turn,
        st().rolls, st().message)
      log("DONE FAILS=" .. fails); love.event.quit(1)
    end
  end
  if t > 150 then log("DONE TIMEOUT GLOBAL"); love.event.quit(1) end
  origUpdate(dt)
end
log("harness installed, steps", #steps)
