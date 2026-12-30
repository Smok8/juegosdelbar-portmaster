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
  if os.getenv("DOMINO_NOSHOT") then return end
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
local function humanTurn()
  local s = st()
  return (s.state == "game" and s.phase == "turn"
    and (s.turn == 1 or s.turn == 3)) or s.state == "passconsole"
end
local function autoHuman(n)
  for _ = 1, n do
    step(function()
      return humanTurn() or st().state == "handover"
        or st().state == "matchover"
    end, function()
      local s = st()
      if s.state == "passconsole" then
        tap(A) -- cojo la consola
      elseif humanTurn() then
        if s.legalCount == 0 then tap(Y) else tap(A) end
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
  check("asiento 3 humano (pareja del 1)",
    st().seats == "human,ai,human,ai", st().seats)
end)
menuTo("Partida a puntos"); tapStep(R1)
step(nil, function() check("partida a 200", st().target == 200) end)
menuTo("Tapete"); tapStep(R1)
step(nil, function()
  check("tema cicla y persiste", st().theme == "rojo"
    and (love.filesystem.read("ajustes.txt") or "")
      :find("theme=rojo", 1, true) ~= nil, st().theme)
end)
menuTo("Fichas"); tapStep(R1)
step(nil, function()
  check("estilo fichas", st().tileStyle == "marfil", st().tileStyle)
end)
menuTo("Jugar")
step(nil, function()
  love.setDeckQueueForTest({ {
    "66", "65", "54", "43", "32", "21", "10",
    "64", "63", "62", "61", "60", "55", "44",
    "53", "52", "51", "50", "42", "41", "40",
    "33", "31", "30", "22", "20", "11", "00",
  } })
end)
tapStep(A)
step(function() return st().state == "game" and st().phase == "deal" end,
  function()
    check("reparto: sale asiento 1 con doble seis",
      st().opener == 1 and st().hand == 1, st().message)
    shot("reparto.png")
  end)
step(function() return humanTurn() end, function()
  local s = st()
  if s.state == "passconsole" then tap(A) end
  check("turno inicial humano con una jugada forzada",
    st().turn == 1 and st().legalCount == 1, st().message)
  shot("mesa-inicio.png")
end)
tapStep(A) -- pone el doble seis
step(function()
  return st().boardCount == 1 and st().phase == "turn"
    or st().state == "passconsole"
end, function()
  check("doble seis en la mesa", st().board == "66", st().board)
  shot("salida.png")
end)
autoHuman(14)
step(function() return st().boardCount >= 8 end, function()
  if st().state == "passconsole" then tap(A) end
  shot("cadena.png")
end)
autoHuman(70)
step(function()
  return st().state == "handover" or st().state == "matchover"
end, function()
  local s = st()
  check("mano 1 terminada con puntos",
    s.handKind ~= nil and s.scores[1] + s.scores[2] > 0,
    s.message)
  check("cuentas coherentes",
    s.counts[1] + s.counts[2] + s.counts[3] + s.counts[4]
      + s.boardCount == 28)
  shot("fin-mano.png")
end)
tapStep(A) -- mano 2: abre el asiento 2
step(function()
  return (st().state == "game" or st().state == "passconsole")
    and st().hand == 2
end, function()
  check("mano 2 abre asiento 2", st().opener == 2, st().message)
end)
autoHuman(12)
step(function() return humanTurn() end, function()
  if st().state == "passconsole" then tap(A) end
  tap(START)
  check("pausa", st().state == "pause", st().state)
  shot("pausa.png")
end)
tapStep(B)
step(nil, function() check("reanuda", st().state == "game") end)
step(function() return humanTurn() end, function()
  if st().state == "passconsole" then tap(A) end
  tap(START)
end)
tapStep(A) -- salir al menú, partida guardada
step(nil, function()
  check("vuelve al menú", st().state == "menu", st().state)
  check("partida guardada", love.filesystem.read("partida.txt") ~= nil)
end)
menuTo("Continuar"); tapStep(A)
step(function()
  return st().state == "game" or st().state == "passconsole"
end, function()
  check("continuar recupera mano 2 y marcador",
    st().hand == 2 and st().scores[1] + st().scores[2] > 0,
    st().message)
  shot("continuar.png")
end)
autoHuman(70)
step(function()
  return st().state == "handover" or st().state == "matchover"
end, function()
  check("mano 2 cerrada", true, st().message)
  shot("fin-mano-2.png")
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
    elseif t - waitStart > 60 then
      fails = fails + 1
      log("TIMEOUT step", idx, st().state, st().phase, st().turn,
        st().board, st().message)
      log("DONE FAILS=" .. fails); love.event.quit(1)
    end
  end
  if t > 180 then log("DONE TIMEOUT GLOBAL"); love.event.quit(1) end
  origUpdate(dt)
end
log("harness installed, steps", #steps)
