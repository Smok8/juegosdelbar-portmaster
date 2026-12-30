-- Harness SOLO copia de prueba (no va en el zip): mando falso con los
-- índices raw H700 probados (A=4 B=5 Y=6 X=7 L1=8 R1=9 Select=10 Start=11).
io.stdout:setvbuf("no")
love.filesystem.write("ajustes.txt", "sound=0\nlevel=facil\n")
love.filesystem.remove("partida.txt")
love.filesystem.remove("marcador.txt")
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
  if os.getenv("BARCOS_NOSHOT") then return end
  love.graphics.captureScreenshot(function(img)
    img:encode("png", name); log("shot", name)
  end)
end
local A, B, X, Y, START, L1, R1 = 4, 5, 7, 6, 11, 8, 9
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
    for i, label in ipairs(labels) do
      if label:find("^" .. prefix) then
        local dist = (i - sel) % #labels
        for _ = 1, dist do love.keypressed("down") end
        break
      end
    end
  end)
end
local function moveCursorTo(x, y)
  local guard = 0
  while st().cursorX < x and guard < 30 do
    love.keypressed("right"); guard = guard + 1
  end
  while st().cursorX > x and guard < 60 do
    love.keypressed("left"); guard = guard + 1
  end
  while st().cursorY < y and guard < 90 do
    love.keypressed("down"); guard = guard + 1
  end
  while st().cursorY > y and guard < 120 do
    love.keypressed("up"); guard = guard + 1
  end
end
local function firstUnknown(shotsStr)
  for i = 1, 100 do
    if shotsStr:sub(i, i) == "." then
      return (i - 1) % 10 + 1, math.floor((i - 1) / 10) + 1
    end
  end
end
local function myTurn()
  local s = st()
  return s.state == "game" and s.phase == "battle" and s.turn == 1
end
local function autoShots(n)
  for _ = 1, n do
    step(function() return myTurn() or st().state == "over" end,
      function()
        if myTurn() then
          local x, y = firstUnknown(st().shots1)
          if x then moveCursorTo(x, y); tap(A) end
        end
      end)
  end
end

step(nil, function()
  check("menu inicial", st().state == "menu", st().state)
  check("menu filas", st().menuCount >= 11, tostring(st().menuCount))
  shot("menu.png")
end)
menuTo("Mar"); tapStep(R1)
step(nil, function()
  check("tema cicla y persiste", st().theme == "turquesa"
    and (love.filesystem.read("ajustes.txt") or "")
      :find("theme=turquesa", 1, true) ~= nil, st().theme)
end)
menuTo("Barcos"); tapStep(R1)
step(nil, function()
  check("estilo barcos", st().shipStyle == "verde", st().shipStyle)
end)
menuTo("Nivel"); tapStep(R1); tapStep(R1)
step(nil, function()
  check("nivel dificil", st().level == "dificil", st().level)
end)
menuTo("Jugar"); tapStep(A)
step(function() return st().state == "game" end, function()
  check("colocación", st().phase == "place" and st().shipIdx == 1,
    st().message)
  shot("colocacion.png")
end)
tapStep(A) -- portaaviones en E5 horizontal
step(nil, function()
  check("barco colocado a mano", st().placed[1] == 1
    and st().shipIdx == 2, st().message)
end)
tapStep(B) -- deshacer
step(nil, function()
  check("deshacer barco", st().placed[1] == 0 and st().shipIdx == 1)
end)
tapStep(X) -- girar
step(nil, function() check("girar no rompe", st().phase == "place") end)
tapStep(Y) -- flota al azar -> batalla
step(function()
  return st().phase == "battle" or st().phase == "anim"
end, function()
  check("batalla tras flota al azar",
    st().placed[1] == 5 and st().placed[2] == 5, st().message)
  shot("batalla.png")
end)
step(function() return myTurn() end, function()
  tap(L1)
  check("pista del almirante", st().hint ~= "", st().hint)
end)
autoShots(3)
step(function() return myTurn() or st().state == "over" end, function()
  check("intercambio de disparos", st().shotCounts[1] >= 1, st().message)
  shot("disparos.png")
end)
-- Pausa, guardar y continuar.
step(function() return myTurn() or st().state == "over" end, function()
  if st().state == "game" then
    tap(START)
    check("pausa", st().state == "pause", st().state)
    shot("pausa.png")
  end
end)
step(nil, function() if st().state == "pause" then tap(B) end end)
step(nil, function()
  if st().state == "game" then
    check("reanuda", true)
    tap(START); tap(A) -- guardar y menú
    check("guardada en menú", st().state == "menu"
      and love.filesystem.read("partida.txt") ~= nil, st().state)
  end
end)
step(nil, function()
  if st().state == "menu" then
    local labels = st().menuLabels
    for i, label in ipairs(labels) do
      if label:find("^Continuar") then
        local dist = (i - st().menuSel) % #labels
        for _ = 1, dist do love.keypressed("down") end
        tap(A)
        break
      end
    end
  end
end)
step(function()
  return st().state == "game" or st().state == "over"
end, function()
  check("continuar recupera flotas", st().placed[1] == 5
    and st().placed[2] == 5, st().message)
  shot("continuar.png")
end)
autoShots(160)
step(function() return st().state == "over" end, function()
  local s = st()
  check("partida completa con ganador", s.winner == 1 or s.winner == 2,
    s.message .. " disparos=" .. s.shotCounts[1]
    .. "/" .. s.shotCounts[2])
  shot("fin.png")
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
      idx = idx + 1; cooldown = 0.03; waitStart = t
    elseif t - waitStart > 60 then
      fails = fails + 1
      log("TIMEOUT step", idx, st().state, st().phase, st().turn,
        st().message)
      log("DONE FAILS=" .. fails); love.event.quit(1)
    end
  end
  if t > 240 then log("DONE TIMEOUT GLOBAL"); love.event.quit(1) end
  origUpdate(dt)
end
log("harness installed, steps", #steps)
