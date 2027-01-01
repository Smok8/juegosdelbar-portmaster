-- Mini Guay: recreación propia de la tragaperras de visores luminosos
-- de los bares españoles de los 80. Créditos ficticios, sin dinero real.
-- Controles raw H700 una sola fuente: A=4 B=5 Y=6 X=7 L1=8 R1=9
-- Select=10 Start=11. Sin gptokeyb en el juego.
if jit then jit.off() end
local E = require("engine")
local W, H = 640, 480
local fonts = {}
local state = "menu" -- menu | game | pause | help
local menuSel, pauseSel = 1, 1
local credits, betIdx, bank = 1000, 1, 0
local stats = { spins=0, won=0, biggest=0, jackpots=0 }
local soundOn = true
local reels = { {pos=1, vel=0, target=1, sym="cereza"},
                {pos=5, vel=0, target=5, sym="limon"},
                {pos=9, vel=0, target=9, sym="naranja"} }
local phase = "idle" -- idle | spinning | win | double
local spinT, winAmount, winLabel, message = 0, 0, "", "Echa una moneda y tira"
local doubleCard, doubleResult, flashT, coinAnim = nil, nil, 0, 0
local timeNow, selectHeld = 0, false
local forced = nil -- solo pruebas

local function save()
  local lines = {
    "credits="..credits, "betIdx="..betIdx, "bank="..bank,
    "sound="..(soundOn and 1 or 0),
    "spins="..stats.spins, "won="..stats.won,
    "biggest="..stats.biggest, "jackpots="..stats.jackpots,
  }
  love.filesystem.write("miniguay.txt", table.concat(lines, "\n").."\n")
end
local function loadSave()
  local data = love.filesystem.read("miniguay.txt")
  if not data then return end
  local t = {}
  for line in data:gmatch("[^\n\r]+") do
    local k, v = line:match("^([^=]+)=(.*)$")
    if k then t[k] = v end
  end
  credits = tonumber(t.credits) or credits
  betIdx = math.max(1, math.min(3, tonumber(t.betIdx) or 1))
  bank = tonumber(t.bank) or 0
  soundOn = t.sound ~= "0"
  stats.spins = tonumber(t.spins) or 0
  stats.won = tonumber(t.won) or 0
  stats.biggest = tonumber(t.biggest) or 0
  stats.jackpots = tonumber(t.jackpots) or 0
end

-- Sonido sintetizado -------------------------------------------------
local function tone(freq, dur, kind, vol, slide)
  if not soundOn then return end
  local rate = 22050
  local n = math.floor(rate * dur)
  local sd = love.sound.newSoundData(n, rate, 16, 1)
  for i = 0, n - 1 do
    local tt = i / rate
    local f = slide and (freq + (slide - freq) * tt / dur) or freq
    local ph = tt * f
    local v
    if kind == "noise" then v = math.random() * 2 - 1
    elseif kind == "square" then v = (ph % 1 < 0.5) and 0.6 or -0.6
    else v = math.sin(ph * 2 * math.pi) end
    local env = math.min(1, (n - i) / (rate * 0.03)) * math.min(1, i / 200 + 0.2)
    sd:setSample(i, v * env * (vol or 0.25))
  end
  local src = love.audio.newSource(sd)
  src:play()
end
local function sCoin() tone(1800, .08, "square", .18); tone(2400, .12, "square", .14) end
local function sTick() tone(900 + math.random(300), .03, "square", .07) end
local function sStop() tone(160, .12, "sine", .35, 70) end
local function sWin(big)
  local notes = big and {523,659,784,1047,784,1047,1319} or {523,659,784}
  for i, f in ipairs(notes) do
    -- pequeña secuencia con fuentes retardadas por duración
    tone(f, .16 + i * .02, "square", .16)
  end
end
local function sLose() tone(300, .25, "sine", .2, 140) end

function love.load()
  math.randomseed(os.time())
  fonts.big = love.graphics.newFont(34)
  fonts.mid = love.graphics.newFont(21)
  fonts.small = love.graphics.newFont(15)
  fonts.tiny = love.graphics.newFont(12)
  loadSave()
end

local function bet() return E.BETS[betIdx] end

local function startSpin()
  if phase == "spinning" or phase == "double" then return end
  if phase == "win" then -- cobrar antes de seguir
    bank = bank + winAmount; winAmount = 0; phase = "idle"
  end
  if credits < bet() then
    credits = credits + 1000
    message = "El camarero te fía 1000 créditos"
    sCoin(); save(); return
  end
  credits = credits - bet()
  stats.spins = stats.spins + 1
  local idx, syms
  if forced then idx, syms = forced.idx, forced.syms; forced = nil
  else idx, syms = E.spin() end
  for r = 1, 3 do
    reels[r].target = idx[r]
    reels[r].sym = syms[r]
    reels[r].vel = 26 + r * 7
    reels[r].stopAt = 0.9 + r * 0.55
    reels[r].stopped = false
  end
  spinT = 0
  phase = "spinning"
  message = "Rodando…"
  coinAnim = 1
  sCoin()
  save()
end

local function finishSpin()
  local r = E.evaluate(reels[1].sym, reels[2].sym, reels[3].sym, bet())
  if r.prize > 0 then
    winAmount = r.prize
    winLabel = r.label
    phase = "win"
    flashT = 2.5
    stats.won = stats.won + r.prize
    if r.prize > stats.biggest then stats.biggest = r.prize end
    if r.kind == "tres" and reels[1].sym == "manzana" then
      stats.jackpots = stats.jackpots + 1
      message = "¡PREMIO GORDO! "..r.prize.." créditos"
    else
      message = r.label..": "..r.prize.." créditos"
    end
    sWin(r.prize >= bet() * 40)
  else
    phase = "idle"
    message = "Sin premio. Otra moneda…"
  end
  save()
end

local function collect()
  if phase ~= "win" then return end
  bank = bank + winAmount
  message = "Cobrado: "..winAmount.." a la bandeja"
  winAmount = 0
  phase = "idle"
  sCoin(); save()
end

local function toCredits()
  if bank <= 0 then message = "La bandeja está vacía"; return end
  credits = credits + bank
  message = bank.." créditos de la bandeja a la máquina"
  bank = 0
  sCoin(); save()
end

local function startDouble()
  if phase ~= "win" or winAmount <= 0 then return end
  phase = "double"
  doubleCard, doubleResult = nil, nil
  message = "Doble o nada: Y rojo, B negro"
end
local function pickDouble(choice)
  if phase ~= "double" or doubleResult then return end
  doubleCard = forced and forced.card or math.random(52)
  forced = nil
  local win, color = E.doubleOrNothing(choice, doubleCard)
  doubleResult = color
  if win then
    winAmount = winAmount * 2
    message = "¡"..color.."! Premio doblado: "..winAmount
    phase = "win"; flashT = 2
    sWin(false)
  else
    message = "Salió "..color..". Premio perdido"
    winAmount = 0
    phase = "idle"
    sLose()
  end
  save()
end

local menuItems = { "Jugar", "Cómo se juega", "Sonido", "Reiniciar créditos" }
local function menuAction()
  if menuSel == 1 then state = "game"
  elseif menuSel == 2 then state = "help"
  elseif menuSel == 3 then soundOn = not soundOn; save()
  elseif menuSel == 4 then
    credits, bank, winAmount = 1000, 0, 0; phase = "idle"; save()
    message = "Créditos reiniciados"
  end
end

local function action(a)
  if state == "menu" then
    if a == "up" then menuSel = menuSel > 1 and menuSel - 1 or #menuItems
    elseif a == "down" then menuSel = menuSel < #menuItems and menuSel + 1 or 1
    elseif a == "confirm" then menuAction() end
  elseif state == "help" then
    if a == "back" or a == "confirm" then state = "menu" end
  elseif state == "pause" then
    if a == "up" then pauseSel = pauseSel > 1 and pauseSel - 1 or 3
    elseif a == "down" then pauseSel = pauseSel < 3 and pauseSel + 1 or 1
    elseif a == "confirm" then
      if pauseSel == 1 then state = "game"
      elseif pauseSel == 2 then soundOn = not soundOn; save()
      else state = "menu" end
    elseif a == "back" then state = "game" end
  elseif state == "game" then
    if a == "pause" then state = "pause"; pauseSel = 1
    elseif phase == "double" then
      if a == "y" then pickDouble("rojo")
      elseif a == "back" then pickDouble("negro") end
    elseif a == "confirm" then startSpin()
    elseif a == "x" then
      betIdx = betIdx % 3 + 1
      message = "Apuesta: "..bet().." créditos"
      sTick(); save()
    elseif a == "y" then startDouble()
    elseif a == "back" then collect()
    elseif a == "l1" then toCredits()
    elseif a == "left" then betIdx = math.max(1, betIdx - 1); save()
    elseif a == "right" then betIdx = math.min(3, betIdx + 1); save()
    end
  end
end

local RAW = { [4]="confirm", [5]="back", [6]="y", [7]="x",
              [8]="l1", [9]="x", [11]="pause" }
function love.joystickpressed(_, button)
  if button == 10 then selectHeld = true; return end
  if button == 11 and selectHeld then love.event.quit(); return end
  local a = RAW[button]
  if a then action(a) end
end
function love.joystickreleased(_, button)
  if button == 10 then selectHeld = false end
end
function love.keypressed(key)
  local map = { up="up", down="down", left="left", right="right",
    ["return"]="confirm", z="confirm", x="back", c="y", v="x",
    p="pause", escape="pause", q="l1" }
  if key == "escape" and state == "menu" then love.event.quit(); return end
  if map[key] then action(map[key]) end
end
local hatPrev = "c"
function love.update(dt)
  timeNow = timeNow + dt
  if flashT > 0 then flashT = flashT - dt end
  if coinAnim > 0 then coinAnim = math.max(0, coinAnim - dt * 1.4) end
  local pads = love.joystick.getJoysticks()
  if pads[1] and pads[1]:getHatCount() > 0 then
    local hat = pads[1]:getHat(1)
    if hat ~= hatPrev then
      if hat == "u" then action("up") elseif hat == "d" then action("down")
      elseif hat == "l" then action("left") elseif hat == "r" then action("right") end
      hatPrev = hat
    end
  end
  if phase == "spinning" then
    spinT = spinT + dt
    local allStopped = true
    for r = 1, 3 do
      local reel = reels[r]
      if not reel.stopped then
        allStopped = false
        if spinT >= reel.stopAt then
          reel.pos = reel.target
          reel.stopped = true
          sStop()
        else
          local before = math.floor(reel.pos)
          reel.pos = reel.pos + reel.vel * dt
          if math.floor(reel.pos) ~= before then sTick() end
        end
      end
    end
    if allStopped then finishSpin() end
  end
end

-- Dibujo -------------------------------------------------------------
local function col(c, a) love.graphics.setColor(c[1], c[2], c[3], a or 1) end
local function text(s, x, y, font, c, align, w)
  love.graphics.setFont(font or fonts.small)
  col(c or {1,1,1})
  if align then love.graphics.printf(s, x, y, w or 200, align)
  else love.graphics.print(s, x, y) end
end
local function rrect(x, y, w, h, r, c)
  col(c); love.graphics.rectangle("fill", x, y, w, h, r, r)
end

-- Símbolo dibujado con vectores + velo de puntos de luz (efecto lámina).
local function drawSymbol(sym, cx, cy, s)
  local c = E.SYMBOLS[sym].color
  love.graphics.push(); love.graphics.translate(cx, cy); love.graphics.scale(s)
  if sym == "manzana" then
    col(c); love.graphics.circle("fill", -7, 6, 17); love.graphics.circle("fill", 7, 6, 17)
    col({0.35,0.2,0.1}); love.graphics.rectangle("fill", -2, -22, 4, 12)
    col({0.25,0.65,0.25}); love.graphics.ellipse("fill", 10, -18, 10, 5)
    col({1,1,1}, .55); love.graphics.circle("fill", -10, 0, 5)
  elseif sym == "campana" then
    col(c); love.graphics.polygon("fill", -16,14, -10,-12, 0,-20, 10,-12, 16,14)
    love.graphics.rectangle("fill", -19, 12, 38, 6)
    love.graphics.circle("fill", 0, 24, 6)
    col({1,1,1}, .5); love.graphics.rectangle("fill", -11, -8, 5, 18)
  elseif sym == "bar" then
    rrect(-27, -15, 54, 30, 5, {0.12,0.12,0.16})
    text("BAR", -27, -13, fonts.mid, {1,0.85,0.25}, "center", 54)
  elseif sym == "siete" then
    text("7", -20, -30, fonts.big, c, "center", 40)
  elseif sym == "uvas" then
    col(c)
    for _, p in ipairs({{-12,-6},{0,-10},{12,-6},{-7,6},{7,6},{0,17}}) do
      love.graphics.circle("fill", p[1], p[2], 10)
    end
    col({0.25,0.65,0.25}); love.graphics.ellipse("fill", 8, -22, 11, 5)
    col({1,1,1}, .45); love.graphics.circle("fill", -14, -10, 3)
  elseif sym == "naranja" then
    col(c); love.graphics.circle("fill", 0, 3, 21)
    col({0.25,0.65,0.25}); love.graphics.ellipse("fill", 7, -19, 10, 5)
    col({1,1,1}, .5); love.graphics.circle("fill", -8, -4, 5)
  elseif sym == "limon" then
    col(c); love.graphics.ellipse("fill", 0, 2, 26, 17)
    love.graphics.circle("fill", -25, 2, 5); love.graphics.circle("fill", 25, 2, 5)
    col({1,1,1}, .55); love.graphics.ellipse("fill", -8, -4, 9, 4)
  elseif sym == "cereza" then
    col({0.25,0.55,0.25}); love.graphics.setLineWidth(3)
    love.graphics.line(-11, 10, 8, -22); love.graphics.line(13, 14, 8, -22)
    love.graphics.ellipse("fill", 15, -22, 10, 5)
    col(c); love.graphics.circle("fill", -12, 14, 13); love.graphics.circle("fill", 14, 18, 13)
    col({1,1,1}, .6); love.graphics.circle("fill", -17, 9, 4); love.graphics.circle("fill", 9, 13, 4)
  elseif sym == "estrella" then
    col(c)
    local pts = {}
    for i = 0, 9 do
      local ang = -math.pi/2 + i * math.pi/5
      local rad = (i % 2 == 0) and 26 or 11
      pts[#pts+1] = math.cos(ang) * rad; pts[#pts+1] = math.sin(ang) * rad
    end
    love.graphics.polygon("fill", pts)
  end
  -- puntos de luz sobre la figura
  col({1,1,1}, .16)
  for gx = -24, 24, 8 do
    for gy = -24, 24, 8 do love.graphics.circle("fill", gx, gy, 1.4) end
  end
  love.graphics.pop()
end

local function drawCabinet()
  -- fondo bar
  rrect(0, 0, W, H, 0, {0.13,0.09,0.07})
  for i = 0, 12 do
    col({0.20,0.14,0.10}, .5)
    love.graphics.rectangle("fill", 0, i * 40, W, 2)
  end
  -- mueble
  rrect(58, 18, 524, 444, 18, {0.55,0.10,0.12})
  rrect(66, 26, 508, 428, 14, {0.93,0.88,0.76})
  -- marquesina
  rrect(82, 38, 476, 64, 10, {0.16,0.10,0.28})
  for i = 0, 23 do
    local on = (math.floor(timeNow * 4) + i) % 2 == 0 or flashT > 0
    col(on and {1,0.8,0.25} or {0.45,0.32,0.15})
    love.graphics.circle("fill", 94 + i * 19.6, 46, 4)
    love.graphics.circle("fill", 94 + i * 19.6, 94, 4)
  end
  text("MINI GUAY", 82, 50, fonts.big, {1,0.85,0.30}, "center", 476)
  -- visores
  for r = 1, 3 do
    local x = 108 + (r - 1) * 148
    rrect(x - 8, 116, 132, 132, 12, {0.25,0.22,0.20})
    rrect(x, 124, 116, 116, 8, {0.98,0.96,0.90})
    love.graphics.setScissor(x, 124, 116, 116)
    local reel = reels[r]
    local frac = reel.pos - math.floor(reel.pos)
    for k = -1, 1 do
      local idx = ((math.floor(reel.pos) + k - 1) % 20) + 1
      local sym = E.STRIPS[r][idx]
      local cy = 182 + (k - frac) * 116
      if reel.stopped or phase ~= "spinning" then
        if k == 0 then drawSymbol(reel.sym, x + 58, 182, 1.35) end
      else
        drawSymbol(sym, x + 58, cy, 1.35)
      end
    end
    love.graphics.setScissor()
    col({0.85,0.15,0.18}, .8)
    love.graphics.rectangle("fill", x, 179, 116, 3)
  end
  -- plan de ganancias
  rrect(82, 260, 300, 118, 8, {0.16,0.10,0.28})
  text("PLAN DE GANANCIAS x apuesta", 92, 266, fonts.tiny, {1,0.85,0.3})
  local rows = {
    {"manzana","x200"},{"campana","x120"},{"bar","x80"},
    {"siete","x60"},{"estrella","x50"},{"uvas","x35"},
    {"naranja","x25"},{"limon","x15"},{"cereza","x10"},
  }
  for i, row in ipairs(rows) do
    local cx = 112 + ((i - 1) % 3) * 92
    local cy = 298 + math.floor((i - 1) / 3) * 24
    drawSymbol(row[1], cx, cy, 0.42)
    text(row[2], cx + 18, cy - 8, fonts.small, {1,1,1})
  end
  text("Cereza a la izquierda x1", 92, 362, fonts.tiny, {0.85,0.85,0.9})
  -- contadores
  rrect(396, 260, 162, 118, 8, {0.10,0.10,0.12})
  text("CRÉDITOS", 406, 266, fonts.tiny, {0.7,0.9,0.7})
  text(tostring(credits), 406, 280, fonts.mid, {0.45,1,0.45})
  text("APUESTA "..bet(), 406, 308, fonts.small, {1,0.85,0.3})
  text("PREMIO "..winAmount, 406, 330, fonts.small, {1,0.55,0.45})
  text("BANDEJA "..bank, 406, 352, fonts.small, {0.75,0.85,1})
  -- botones luminosos
  local btns = {
    {"A TIRAR", phase ~= "spinning"}, {"X APUESTA", true},
    {"Y DOBLE", phase == "win"}, {"B COBRAR", phase == "win"},
  }
  for i, b in ipairs(btns) do
    local x = 92 + (i - 1) * 118
    local on = b[2] and (math.floor(timeNow * 3) % 2 == 0 or phase ~= "win")
    rrect(x, 392, 104, 34, 8, on and {0.80,0.15,0.18} or {0.45,0.30,0.30})
    text(b[1], x, 400, fonts.small, {1,1,1}, "center", 104)
  end
  -- bandeja
  rrect(150, 434, 340, 20, 8, {0.35,0.35,0.38})
  for i = 1, math.min(14, math.floor(bank / 25)) do
    col({0.95,0.80,0.25})
    love.graphics.circle("fill", 175 + i * 20, 444, 7)
  end
  if coinAnim > 0 then
    col({0.95,0.80,0.25})
    love.graphics.circle("fill", 540, 120 + (1 - coinAnim) * 60, 10)
  end
  text(message, 70, 458, fonts.small, {0.95,0.88,0.70}, "center", 500)
end

local function drawDouble()
  rrect(170, 150, 300, 180, 12, {0.10,0.10,0.14})
  text("DOBLE O NADA", 170, 162, fonts.mid, {1,0.85,0.3}, "center", 300)
  text("Premio: "..winAmount, 170, 192, fonts.small, {1,1,1}, "center", 300)
  rrect(205, 224, 100, 62, 8, {0.80,0.12,0.16})
  text("Y ROJO", 205, 244, fonts.mid, {1,1,1}, "center", 100)
  rrect(335, 224, 100, 62, 8, {0.08,0.08,0.10})
  text("B NEGRO", 335, 244, fonts.mid, {1,1,1}, "center", 100)
end

local function drawMenu()
  drawCabinet()
  rrect(170, 128, 300, 224, 12, {0.10,0.08,0.16})
  text("Tragaperras", 170, 140, fonts.small, {0.85,0.85,0.9}, "center", 300)
  for i, item in ipairs(menuItems) do
    local label = item
    if i == 3 then label = "Sonido: "..(soundOn and "sí" or "no") end
    local y = 172 + (i - 1) * 40
    if i == menuSel then rrect(196, y - 4, 248, 34, 8, {0.80,0.15,0.18}) end
    text(label, 170, y, fonts.mid, {1,1,1}, "center", 300)
  end
  text("Créditos ficticios · sin dinero real", 170, 336, fonts.tiny,
       {0.75,0.75,0.8}, "center", 300)
end

local function drawHelp()
  rrect(0, 0, W, H, 0, {0.13,0.09,0.07})
  rrect(70, 36, 500, 408, 14, {0.93,0.88,0.76})
  text("CÓMO SE JUEGA", 70, 52, fonts.big, {0.55,0.10,0.12}, "center", 500)
  local lines = {
    "Echa créditos ficticios y tira de los visores.",
    "Apuesta 25, 50 o 100 con X. A tira.",
    "Tres figuras iguales pagan según el plan.",
    "Tres manzanas con 25: premio gordo de 5000.",
    "Cereza en el visor izquierdo: devuelve la apuesta.",
    "",
    "Con premio puedes cobrar con B a la bandeja,",
    "o arriesgarlo al Doble o Nada con Y:",
    "rojo o negro, si aciertas se dobla.",
    "L1 pasa la bandeja a créditos.",
    "",
    "Start pausa · Select+Start salir.",
    "Sin dinero real: solo nostalgia y luces.",
  }
  for i, l in ipairs(lines) do
    text(l, 100, 104 + (i - 1) * 24, fonts.small, {0.22,0.16,0.12})
  end
  text("B volver", 70, 414, fonts.small, {0.55,0.10,0.12}, "center", 500)
end

local function drawPause()
  drawCabinet()
  rrect(190, 150, 260, 180, 12, {0.10,0.08,0.16})
  text("PAUSA", 190, 164, fonts.mid, {1,0.85,0.3}, "center", 260)
  local items = { "Seguir", "Sonido: "..(soundOn and "sí" or "no"), "Menú" }
  for i, item in ipairs(items) do
    local y = 204 + (i - 1) * 38
    if i == pauseSel then rrect(216, y - 4, 208, 32, 8, {0.80,0.15,0.18}) end
    text(item, 190, y, fonts.mid, {1,1,1}, "center", 260)
  end
end

function love.draw()
  if state == "menu" then drawMenu()
  elseif state == "help" then drawHelp()
  elseif state == "pause" then drawPause()
  else
    drawCabinet()
    if phase == "double" then drawDouble() end
  end
end

-- Solo para el harness de pruebas.
function love.getStateForTest()
  return { state=state, phase=phase, credits=credits, bank=bank,
           win=winAmount, bet=bet(), menuSel=menuSel,
           syms={reels[1].sym, reels[2].sym, reels[3].sym},
           message=message, stats=stats }
end
function love.forceForTest(idx, syms, card)
  forced = { idx=idx, syms=syms, card=card }
end
