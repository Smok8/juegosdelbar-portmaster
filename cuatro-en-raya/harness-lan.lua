-- Harness LAN SOLO copia de prueba: dos instancias en localhost.
-- Rol por variable de entorno CUATRO_LAN_ROLE=host|guest.
local role = os.getenv("CUATRO_LAN_ROLE") or "host"
print("[lan] saveDir", love.filesystem.getSaveDirectory())
print("[lan] write ajustes", love.filesystem.write("ajustes.txt",
  "side=r\nlevel=medio\ntc=sin\njoin_ip=127.0.0.1\n"))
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
local function log(...) print("[lan-" .. role .. "]", ...) end
local function check(name, cond, extra)
  if cond then log("PASS", name, extra or "")
  else fails = fails + 1; log("FAIL", name, extra or "") end
end
local A, B, X, START = 4, 5, 7, 11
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

if role == "host" then
  menuTo("LAN: crear"); tapStep(A)
  step(function() return st().state == "game" end, function()
    check("host partida LAN", st().mode == "lan" and st().human == "r"
      and st().turn == "r", st().message)
  end)
  colTo(4); tapStep(A); waitStep(4)
  step(function() return st().history >= 2 end, function()
    check("host recibe jugada guest", st().moves == "43", st().moves)
  end)
  colTo(4); tapStep(A); waitStep(4)
  step(function() return st().state == "over" end, function()
    check("host gana por rendicion", st().message:find("rendido") ~= nil,
      st().message)
  end)
  tapStep(A) -- pedir revancha
  step(function()
    return st().state == "game" and st().history == 0
  end, function()
    check("revancha LAN colores cambiados", st().human == "y"
      and st().turn == "y", st().message)
  end)
  waitStep(10) -- no cerrar antes de que el guest vea la revancha
  step(nil, function()
    log(fails == 0 and "DONE ALL PASS" or ("DONE FAILS=" .. fails))
    love.event.quit(fails == 0 and 0 or 1)
  end)
else
  waitStep(10) -- dar tiempo al host a escuchar
  menuTo("LAN: unirse"); tapStep(A)
  waitStep(6)
  -- Primera fila: "Conectar a 127.0.0.1" (sin descubiertas en local)
  tapStep(A)
  step(function() return st().state == "game" end, function()
    check("guest partida LAN", st().mode == "lan" and st().human == "y"
      and st().turn == "r", st().message)
  end)
  step(function() return st().history >= 1 end, function()
    check("guest recibe jugada host", st().moves == "4", st().moves)
  end)
  waitStep(4)
  colTo(3); tapStep(A); waitStep(4)
  step(function() return st().history >= 3 end, function()
    check("guest recibe segunda", st().moves == "434", st().moves)
  end)
  waitStep(4)
  tapStep(START); tapStep(X) -- rendirse
  step(nil, function()
    check("guest rendido", st().state == "over", st().state)
  end)
  waitStep(6)
  tapStep(A) -- aceptar revancha
  step(function()
    return st().state == "game" and st().history == 0
  end, function()
    check("revancha LAN guest rojo", st().human == "r"
      and st().turn == "y", st().message)
    log(fails == 0 and "DONE ALL PASS" or ("DONE FAILS=" .. fails))
    love.event.quit(fails == 0 and 0 or 1)
  end)
end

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
    elseif t - waitStart > 40 then
      fails = fails + 1
      log("TIMEOUT step", idx, st().state, st().moves, st().message)
      log("DONE FAILS=" .. fails); love.event.quit(1)
    end
  end
  if t > 120 then log("DONE TIMEOUT GLOBAL"); love.event.quit(1) end
  origUpdate(dt)
end
log("harness LAN installed, steps", #steps)
