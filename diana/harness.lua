-- Harness SOLO copia de prueba (no va en el zip): mando falso raw
-- H700 A=4 B=5 Y=6 X=7 L1=8 R1=9 Select=10 Start=11, ejes analógicos.
io.stdout:setvbuf("no")
love.filesystem.write("ajustes.txt",
  "sound=0\nmode=countup\nseats=human,ai,off,off\nlevel=medio\n")
love.filesystem.remove("partida.txt")
local pad = { buttons={}, hat="c", axes={0,0,0,0} }
local fake = {}
function fake:getID() return 1 end
function fake:getName() return "RG40XX-H (fake)" end
function fake:getGUID() return "19000000010000000100000000010000" end
function fake:getButtonCount() return 17 end
function fake:getAxisCount() return 4 end
function fake:getHatCount() return 1 end
function fake:isDown(...)
  for _, i in ipairs({...}) do if pad.buttons[i] then return true end end
  return false
end
function fake:getHat() return pad.hat end
function fake:getAxis(i) return pad.axes[i] or 0 end
love.joystick.getJoysticks = function() return { fake } end

local fails, t, idx, cooldown, waitStart = 0, 0, 1, 0, 0
local function log(...) print("[harness]", ...) end
local function check(name, cond, extra)
  if cond then log("PASS", name, extra or "")
  else fails = fails + 1; log("FAIL", name, extra or "") end
end
local function shot(name)
  if os.getenv("DIANA_NOSHOT") then return end
  love.graphics.captureScreenshot(function(img)
    img:encode("png", name); log("shot", name)
  end)
end
local A, B, X, START, L1, R1 = 4, 5, 7, 11, 8, 9
local function tap(i)
  pad.buttons[i] = true; love.joystickpressed(fake, i)
  pad.buttons[i] = false; love.joystickreleased(fake, i)
end
local function st() return love.getStateForTest() end
local steps = {}
local function step(when, act) steps[#steps+1] = { when=when, act=act } end
local function tapStep(i) step(nil, function() tap(i) end) end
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
local function myAim()
  local s = st()
  return s.state == "game" and s.phase == "aim" and s.turn == 1
end
local function throwPower()
  -- Mantener A y soltar en zona verde.
  step(function() return myAim() or st().state == "over" end, function()
    if myAim() then
      pad.buttons[A] = true; love.joystickpressed(fake, A)
    end
  end)
  step(function()
    return st().power >= 62 or st().state == "over"
      or not pad.buttons[A]
  end, function()
    if pad.buttons[A] then
      pad.buttons[A] = false; love.joystickreleased(fake, A)
    end
  end)
end

step(nil, function()
  check("menu inicial", st().state == "menu", st().state)
  check("menu filas", st().menuCount >= 13, tostring(st().menuCount))
  shot("menu.png")
end)
menuTo("Tema"); tapStep(R1)
step(nil, function()
  check("tema cicla y persiste", st().theme == "maquina"
    and (love.filesystem.read("ajustes.txt") or "")
      :find("theme=maquina", 1, true) ~= nil, st().theme)
end)
menuTo("Jugar"); tapStep(A)
step(function() return st().state == "game" end, function()
  check("partida countup 2 jugadores", st().players == 2
    and st().mode == "countup", st().message)
  shot("diana.png")
end)
-- Dardo 1: gesto stick derecho abajo -> arriba.
step(myAim, function() pad.axes[4] = 0.85 end)
step(nil, function() end)
step(nil, function() pad.axes[4] = -0.85 end)
step(function() return st().darts >= 1 or st().phase == "flight" end,
  function()
    pad.axes[4] = 0
    check("gesto stick derecho lanza", true, st().message)
  end)
-- Dardos 2 y 3 con barra de potencia.
throwPower(); throwPower()
step(function()
  return st().turn == 2 or st().state == "over"
end, function()
  check("turno pasa a la IA", true, st().message)
  shot("turno-ia.png")
end)
-- Pausa/guardar/continuar cuando vuelva mi turno.
step(myAim, function()
  tap(START)
  check("pausa", st().state == "pause", st().state)
  shot("pausa.png")
end)
step(nil, function() if st().state == "pause" then tap(B) end end)
step(myAim, function()
  tap(X) -- pista
  check("pista sin romper", st().state == "game")
  tap(START)
  love.keypressed("down"); love.keypressed("down"); tap(A)
  check("menu con partida guardada", st().state == "menu"
    and love.filesystem.read("partida.txt") ~= nil, st().state)
end)
menuTo("Continuar"); tapStep(A)
step(function() return st().state == "game" end, function()
  check("continuar recupera", st().players == 2, st().message)
  shot("continuar.png")
end)
-- Terminar la partida countup tirando con potencia.
for _ = 1, 30 do throwPower() end
step(function() return st().state == "over" end, function()
  check("partida completa hasta ganador", st().winner ~= nil,
    st().message .. " scores=" .. st().scores)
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
    elseif t - waitStart > 40 then
      fails = fails + 1
      log("TIMEOUT step", idx, st().state, st().phase, st().turn,
        st().message)
      log("DONE FAILS=" .. fails); love.event.quit(1)
    end
  end
  if t > 140 then log("DONE TIMEOUT GLOBAL"); love.event.quit(1) end
  origUpdate(dt)
end
log("harness installed, steps", #steps)
