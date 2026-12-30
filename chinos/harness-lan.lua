-- Harness LAN SOLO copia de prueba: mesa de 4 en localhost
-- (anfitrión + dos invitados + una IA de relleno).
-- Rol por variable de entorno CHINOS_LAN_ROLE=host|guest2|guest3.
io.stdout:setvbuf("no")
local role = os.getenv("CHINOS_LAN_ROLE") or "host"
local mySeat = role == "host" and 1 or role == "guest2" and 2 or 3
print("[lan] role", role, "saveDir", love.filesystem.getSaveDirectory())
love.filesystem.write("ajustes.txt",
  "join_ip=127.0.0.1\nlevel=facil\nmode=manos5\nlan_ai=0\nsound=0\n")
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
local A, START, R1 = 4, 11, 9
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
local function myAction()
  local s = st()
  if s.state ~= "game" then return false end
  if s.phase == "hide" and s.hidden[mySeat] == -1 then return true end
  if s.phase == "call" and s.turn == mySeat then return true end
  return false
end
local function doMine()
  local s = st()
  if s.phase == "hide" then
    local want = mySeat - 1 -- 0, 1 y 2 monedas
    while st().choice < want do love.keypressed("right") end
    while st().choice > want do love.keypressed("left") end
    tap(A)
  elseif s.phase == "call" then
    local taken = {}
    for seat = 1, 4 do
      if s.calls[seat] >= 0 then taken[s.calls[seat]] = true end
    end
    local want = 3 + mySeat
    while taken[want] do want = want + 1 end
    local guard = 0
    while st().choice ~= want and guard < 30 do
      love.keypressed(st().choice < want and "right" or "left")
      guard = guard + 1
    end
    tap(A)
  end
end
local function autoMine(n)
  for _ = 1, n do
    step(function()
      return myAction() or st().state == "roundover"
        or st().state == "matchover"
    end, function()
      if myAction() then doMine() end
    end)
  end
end

if role == "host" then
  menuTo("LAN: crear"); tapStep(A)
  step(function() return st().lanPlayers == 3 end, function()
    check("sala con 3 humanos", true, st().lanStatus)
  end)
  tapStep(R1) -- una IA de relleno: mesa de 4
  waitStep(4)
  tapStep(A) -- empezar
  step(function() return st().state == "game" end, function()
    check("mesa LAN de 4", st().players == 4 and st().lanSeat == 1,
      st().message)
  end)
else
  waitStep(role == "guest2" and 12 or 24)
  menuTo("LAN: unirse"); tapStep(A)
  waitStep(6)
  tapStep(A) -- conectar a 127.0.0.1 guardada
  step(function() return st().state == "game" end, function()
    check("invitado en mesa de 4", st().players == 4
      and st().lanSeat == mySeat, st().message)
  end)
end
autoMine(6)
step(function()
  return st().state == "roundover" or st().state == "matchover"
end, function()
  local s = st()
  local calls = 0
  for seat = 1, 4 do if s.calls[seat] >= 0 then calls = calls + 1 end end
  check("mano LAN cerrada con 4 cantadas y puños revelados",
    calls == 4 and s.hidden[1] == 0 and s.hidden[2] == 1
    and s.hidden[3] == 2, s.message .. " hidden="
    .. table.concat(s.hidden, ","))
end)
tapStep(A) -- listo para la mano 2
step(function()
  return st().state == "game" and st().hand == 2
end, function()
  check("mano 2 LAN", st().starter == 2, st().message)
end)
if role == "guest3" then
  waitStep(6)
  tapStep(START)
  step(nil, function() tap(7) end) -- X retirarse, la IA lleva el puño
  waitStep(10)
  step(nil, function()
    log(fails == 0 and "DONE ALL PASS" or ("DONE FAILS=" .. fails))
    love.event.quit(fails == 0 and 0 or 1)
  end)
else
  autoMine(8)
  step(function()
    return st().state == "roundover" or st().state == "matchover"
  end, function()
    check("mano 2 cerrada tras retirada", true, st().message)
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
      idx = idx + 1; cooldown = 0.05; waitStart = t
    elseif t - waitStart > 60 then
      fails = fails + 1
      log("TIMEOUT step", idx, st().state, st().phase, st().turn,
        st().message, st().lanStatus)
      log("DONE FAILS=" .. fails); love.event.quit(1)
    end
  end
  if t > 180 then log("DONE TIMEOUT GLOBAL"); love.event.quit(1) end
  origUpdate(dt)
end
log("harness LAN installed, steps", #steps)
