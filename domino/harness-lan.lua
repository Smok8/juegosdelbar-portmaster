-- Harness LAN SOLO copia de prueba: mesa de 4 en localhost
-- (anfitrión + dos invitados + una IA de relleno).
-- Rol por variable de entorno DOMINO_LAN_ROLE=host|guest2|guest3.
io.stdout:setvbuf("no")
local role = os.getenv("DOMINO_LAN_ROLE") or "host"
local mySeat = role == "host" and 1 or role == "guest2" and 2 or 3
print("[lan] role", role, "saveDir", love.filesystem.getSaveDirectory())
love.filesystem.write("ajustes.txt",
  "join_ip=127.0.0.1\nlevel=facil\ntarget=200\nlan_ai=3\nsound=0\n")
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
local A, B, Y, X, START = 4, 5, 6, 7, 11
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
local function myTurn()
  local s = st()
  return s.state == "game" and s.phase == "turn" and s.turn == mySeat
end
local function autoMine(n)
  for _ = 1, n do
    step(function()
      return myTurn() or st().state == "handover"
        or st().state == "matchover"
    end, function()
      if myTurn() then
        if st().legalCount == 0 then tap(Y) else tap(A) end
      end
    end)
  end
end

if role == "host" then
  menuTo("LAN: crear"); tapStep(A)
  step(function() return st().lanPlayers == 3 end, function()
    check("sala con 3 humanos", true, st().lanStatus)
  end)
  waitStep(4)
  tapStep(A) -- empezar: 3 humanos + 1 IA de relleno
  step(function() return st().state == "game" end, function()
    check("mesa LAN de 4 por parejas",
      st().types == "human,human,human,ai" and st().lanSeat == 1,
      st().message)
    check("anfitrión ve su mano de 7",
      select(2, st().viewHand:gsub("-", "-")) == 6, st().viewHand)
  end)
else
  waitStep(role == "guest2" and 12 or 24)
  menuTo("LAN: unirse"); tapStep(A)
  waitStep(6)
  tapStep(A) -- conectar a 127.0.0.1 guardada
  step(function() return st().state == "game" end, function()
    check("invitado en mesa de 4",
      st().types == "human,human,human,ai" and st().lanSeat == mySeat,
      st().message)
  end)
  step(function() return st().phase ~= "waiting" end, function()
    check("invitado recibe solo su mano de 7",
      select(2, st().viewHand:gsub("-", "-")) == 6, st().viewHand)
  end)
end
autoMine(40)
step(function()
  return st().state == "handover" or st().state == "matchover"
end, function()
  local s = st()
  check("mano 1 LAN cerrada con marcador",
    s.scores[1] + s.scores[2] > 0, s.message)
  check("cuentas LAN coherentes",
    s.counts[1] + s.counts[2] + s.counts[3] + s.counts[4]
      + s.boardCount == 28,
    table.concat(s.counts, ",") .. " +" .. s.boardCount)
end)
tapStep(A) -- listo para la mano 2
step(function()
  return st().state == "game" and st().hand == 2
end, function()
  check("mano 2 LAN abre asiento 2", st().opener == 2, st().message)
end)
if role == "guest3" then
  waitStep(6)
  tapStep(START); tapStep(X) -- abandonar: la IA lleva el asiento
  waitStep(10)
  step(nil, function()
    check("invitado abandona al menú", st().state == "menu", st().state)
    log(fails == 0 and "DONE ALL PASS" or ("DONE FAILS=" .. fails))
    love.event.quit(fails == 0 and 0 or 1)
  end)
else
  autoMine(50)
  step(function()
    return st().state == "handover" or st().state == "matchover"
  end, function()
    check("mano 2 cerrada tras abandono (IA de relevo)",
      st().types:find("ai", 1, true) ~= nil, st().message)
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
    elseif t - waitStart > 90 then
      fails = fails + 1
      log("TIMEOUT step", idx, st().state, st().phase, st().turn,
        st().board, st().message, st().lanStatus)
      log("DONE FAILS=" .. fails); love.event.quit(1)
    end
  end
  if t > 240 then log("DONE TIMEOUT GLOBAL"); love.event.quit(1) end
  origUpdate(dt)
end
log("harness LAN installed, steps", #steps)
