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
  if os.getenv("CHINOS_NOSHOT") then return end
  love.graphics.captureScreenshot(function(img)
    img:encode("png", name); log("shot", name)
  end)
end
local A, B, START, L1, R1 = 4, 5, 11, 8, 9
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
local function humanAction()
  local s = st()
  if s.state ~= "game" then return false end
  if s.phase == "pass" then return true end
  if s.phase == "hide" and (s.turn == 1 or s.turn == 3) then return true end
  if s.phase == "call" and (s.turn == 1 or s.turn == 3) then return true end
  return false
end
local function doHuman()
  local s = st()
  if s.phase == "pass" then tap(A)
  elseif s.phase == "hide" then
    -- Asiento 1 esconde 2, asiento 3 esconde 0.
    local want = s.turn == 1 and 2 or 0
    while st().choice < want do love.keypressed("right") end
    while st().choice > want do love.keypressed("left") end
    tap(A)
  elseif s.phase == "call" then
    local want = s.turn == 1 and 5 or 4
    local taken = {}
    for seat = 1, 4 do
      if s.calls[seat] >= 0 then taken[s.calls[seat]] = true end
    end
    while taken[want] do want = want + 1 end
    local guard = 0
    while st().choice ~= want and guard < 30 do
      love.keypressed(st().choice < want and "right" or "left")
      guard = guard + 1
    end
    tap(A)
  end
end
local function autoHands(n)
  for _ = 1, n do
    step(function()
      return humanAction() or st().state == "roundover"
        or st().state == "matchover"
    end, function()
      if humanAction() then doHuman() end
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
  check("asiento 3 humano", st().seats:find("human,ai,human") ~= nil,
    st().seats)
end)
menuTo("Asiento 4"); tapStep(R1); tapStep(R1)
step(nil, function()
  check("mesa de 4 mezcla humano/IA",
    st().seats == "human,ai,human,ai", st().seats)
end)
menuTo("Partida"); tapStep(R1); tapStep(R1)
step(nil, function()
  check("partida a 2 manos", st().modeOpt == "manos2", st().modeOpt)
end)
menuTo("Tapete"); tapStep(R1)
step(nil, function()
  check("tema cicla y persiste", st().theme == "rojo"
    and (love.filesystem.read("ajustes.txt") or "")
      :find("theme=rojo", 1, true) ~= nil, st().theme)
end)
menuTo("Monedas"); tapStep(R1)
step(nil, function()
  check("estilo monedas", st().coinStyle == "plata", st().coinStyle)
end)
menuTo("Jugar"); tapStep(A)
step(function() return st().state == "game" end, function()
  check("partida 4 jugadores, pase de consola",
    st().players == 4 and st().phase == "pass", st().message)
  shot("pase-consola.png")
end)
tapStep(A) -- listo asiento 1
step(function() return st().phase == "hide" end, function()
  check("esconder asiento 1", st().turn == 1, st().message)
  shot("esconder.png")
end)
autoHands(10)
waitStep(24)
step(function()
  return st().state == "roundover" or st().state == "matchover"
end, function()
  local s = st()
  local calls = 0
  for seat = 1, 4 do if s.calls[seat] >= 0 then calls = calls + 1 end end
  check("mano 1 cerrada con 4 cantadas", calls == 4, s.message)
  check("puños revelados", s.hidden[1] == 2 and s.hidden[3] == 0,
    table.concat(s.hidden, ","))
  shot("revelar.png")
end)
if true then
  step(function()
    return st().state == "roundover" or st().state == "matchover"
  end, function()
    if st().state == "roundover" then tap(A) end
  end)
end
step(function()
  return st().state == "game" and st().hand == 2
    or st().state == "matchover"
end, function()
  check("mano 2 o fin", true, st().message)
end)
-- Pausa, guardar y continuar en la mano 2 si sigue la partida.
step(function()
  return humanAction() or st().state == "matchover"
end, function()
  if st().state == "game" then
    tap(START)
    check("pausa", st().state == "pause", st().state)
    shot("pausa.png")
  end
end)
step(nil, function()
  if st().state == "pause" then tap(B) end
end)
step(nil, function()
  if st().state == "game" then
    check("reanuda", true)
    tap(START); tap(A) -- guardar y menú
    check("vuelve al menú con partida guardada",
      st().state == "menu"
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
  return st().state == "game" or st().state == "matchover"
end, function()
  check("continuar recupera la partida", st().hand >= 2, st().message)
  shot("continuar.png")
end)
autoHands(40)
step(function()
  return st().state == "roundover" or st().state == "matchover"
end, function()
  check("mano tras continuar cerrada", true, st().message)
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
      idx = idx + 1; cooldown = 0.05; waitStart = t
    elseif t - waitStart > 45 then
      fails = fails + 1
      log("TIMEOUT step", idx, st().state, st().phase, st().turn,
        st().message)
      log("DONE FAILS=" .. fails); love.event.quit(1)
    end
  end
  if t > 150 then log("DONE TIMEOUT GLOBAL"); love.event.quit(1) end
  origUpdate(dt)
end
log("harness installed, steps", #steps)
