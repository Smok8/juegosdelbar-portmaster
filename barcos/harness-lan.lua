-- Harness LAN SOLO copia de prueba: 2 consolas en localhost.
-- Rol por variable de entorno BARCOS_LAN_ROLE=host|guest.
io.stdout:setvbuf("no")
local role = os.getenv("BARCOS_LAN_ROLE") or "host"
local mySeat = role == "host" and 1 or 2
print("[lan] role", role, "saveDir", love.filesystem.getSaveDirectory())
love.filesystem.write("ajustes.txt",
  "join_ip=127.0.0.1\nlevel=facil\nsound=0\n")
love.filesystem.remove("partida.txt")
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
local A, Y, X, START = 4, 6, 7, 11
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
  return s.state == "game" and s.phase == "battle" and s.turn == mySeat
end
local function autoShots(n)
  for _ = 1, n do
    step(function() return myTurn() or st().state == "over" end,
      function()
        if myTurn() then
          local mine = mySeat == 1 and st().shots1 or st().shots2
          local x, y = firstUnknown(mine)
          if x then moveCursorTo(x, y); tap(A) end
        end
      end)
  end
end

if role == "host" then
  menuTo("LAN: crear"); tapStep(A)
  step(function() return st().lanPlayers == 2 end, function()
    check("rival conectado", true, st().lanStatus)
  end)
  tapStep(A) -- empezar
  step(function() return st().state == "game" end, function()
    check("anfitrión colocando", st().phase == "place"
      and st().lanSeat == 1, st().message)
  end)
else
  waitStep(16)
  menuTo("LAN: unirse"); tapStep(A)
  waitStep(6)
  tapStep(A) -- conectar a 127.0.0.1 guardada
  step(function() return st().state == "game" end, function()
    check("invitado colocando", st().phase == "place"
      and st().lanSeat == 2, st().message)
  end)
end
tapStep(Y) -- flota al azar
step(function()
  return st().phase == "battle" or st().phase == "anim"
    or st().phase == "waitfleet"
end, function()
  check("flota colocada, esperando batalla",
    st().placed[mySeat] == 5, st().message)
end)
autoShots(180)
step(function() return st().state == "over" end, function()
  local s = st()
  check("partida LAN completa validada",
    s.winner == 1 or s.winner == 2,
    s.message .. " disparos=" .. s.shotCounts[1]
    .. "/" .. s.shotCounts[2])
  -- El invitado nunca recibió la flota del anfitrión.
  if role == "guest" then
    check("tablero rival oculto al invitado", s.placed[1] == 0,
      "placed1=" .. s.placed[1])
  end
end)
tapStep(A) -- revancha
step(function()
  return st().state == "game" and st().phase == "place"
end, function()
  check("revancha recolocando", true, st().message)
end)
if role == "guest" then
  waitStep(8)
  tapStep(START)
  step(nil, function() tap(X) end) -- retirarse
  waitStep(10)
  step(nil, function()
    log(fails == 0 and "DONE ALL PASS" or ("DONE FAILS=" .. fails))
    love.event.quit(fails == 0 and 0 or 1)
  end)
else
  step(function() return st().state == "over" end, function()
    check("retirada del rival recibida", st().winner == 1, st().message)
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
      idx = idx + 1; cooldown = 0.03; waitStart = t
    elseif t - waitStart > 90 then
      fails = fails + 1
      log("TIMEOUT step", idx, st().state, st().phase, st().turn,
        st().message, st().lanStatus)
      log("DONE FAILS=" .. fails); love.event.quit(1)
    end
  end
  if t > 300 then log("DONE TIMEOUT GLOBAL"); love.event.quit(1) end
  origUpdate(dt)
end
log("harness LAN installed, steps", #steps)
