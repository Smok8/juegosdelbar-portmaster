-- Harness LAN SOLO copia de prueba: DIANA_LAN_ROLE=host|guest.
io.stdout:setvbuf("no")
local ROLE = os.getenv("DIANA_LAN_ROLE") or "host"
love.filesystem.write("ajustes.txt",
  "sound=0\nmode=countup\njoinIp=127.0.0.1\nlanAi=0\n")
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

local fails, t = 0, 0
local function log(...) print("[lan-" .. ROLE .. "]", ...) end
local function check(name, cond, extra)
  if cond then log("PASS", name, extra or "")
  else fails = fails + 1; log("FAIL", name, extra or "") end
end
local A = 4
local function tap(i)
  pad.buttons[i] = true; love.joystickpressed(fake, i)
  pad.buttons[i] = false; love.joystickreleased(fake, i)
end
local function st() return love.getStateForTest() end
local stage, stageT, throws = 0, 0, 0
local function menuTo(prefix)
  local labels, sel = st().menuLabels, st().menuSel
  for i, label in ipairs(labels) do
    if label:find("^" .. prefix) then
      local dist = (i - sel) % #labels
      for _ = 1, dist do love.keypressed("down") end
      return true
    end
  end
  return false
end
local origUpdate = love.update
love.update = function(dt)
  t = t + dt; stageT = stageT + dt
  local s = st()
  if stage == 0 and s.state == "menu" and stageT > 0.3 then
    if ROLE == "host" then menuTo("LAN: crear") else menuTo("LAN: unirse") end
    tap(A); stage, stageT = 1, 0
  elseif stage == 1 and ROLE == "guest" and s.state == "lanjoin"
    and stageT > 0.5 then
    -- Fila IP guardada: descubiertas + 1; sin descubiertas es la 1.
    tap(A); stage, stageT = 2, 0
  elseif stage == 1 and ROLE == "host" and s.state == "lanwait"
    and stageT > 4 then
    tap(A); stage, stageT = 2, 0 -- empieza con el invitado dentro
  elseif stage == 2 and s.state == "game" then
    check("partida LAN arrancada", s.players == 2,
      "seat=" .. tostring(s.lanMySeat))
    stage, stageT = 3, 0
  elseif stage == 3 then
    if s.state == "over" then
      check("partida LAN completa", s.winner ~= nil,
        s.message .. " scores=" .. s.scores .. " tiros=" .. throws)
      log(fails == 0 and "DONE ALL PASS" or ("DONE FAILS=" .. fails))
      love.event.quit(fails == 0 and 0 or 1)
    elseif s.state == "game" and s.phase == "aim"
      and s.turn == s.lanMySeat and stageT > 0.25 then
      pad.buttons[A] = true; love.joystickpressed(fake, A)
      stage, stageT = 4, 0
    end
  elseif stage == 4 and s.power >= 62 then
    pad.buttons[A] = false; love.joystickreleased(fake, A)
    throws = throws + 1
    stage, stageT = 3, 0
  end
  if t > 120 then
    log("TIMEOUT", s.state, s.phase, s.turn, s.message, s.lanStatus)
    love.event.quit(1)
  end
  origUpdate(dt)
end
log("harness LAN instalado rol", ROLE)
