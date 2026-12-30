-- Cubilete para PortMaster (v1, Smok).
-- Juego propio en LÖVE en el estilo de las apps de mesa de HeyPuter:
-- español, 640x480, todo con mando, sin assets externos.
-- Mesa de 2 a 4 jugadores mezclando humanos e IA en la misma consola,
-- o LAN hasta 4 consolas (con IA de relleno si el anfitrión quiere).
-- Cinco dados de póker (As, K, Q, J, roja 10, negra 9), hasta tres
-- tiradas por turno apartando dados; gana la ronda la mejor jugada
-- (repóker > póker > full > escalera > trío > doble pareja > pareja
-- > nada) y la partida quien llegue antes a las rondas pactadas.
-- Controles (rótulos físicos H700, índices raw, una sola fuente):
--   Cruceta/stick elegir dado   A apartar / confirmar / tirar
--   X tirar dados               Y plantarse
--   L1 pista (solo local)       B/Start pausa
--   L/R en menús cambiar opción Select+Start salir
-- Sin JIT: en el taller, LÖVE 11.3/LuaJIT ARM caía con segfault en
-- plena partida; interpretado sobra para este juego y la IA exacta
-- sigue decidiendo en milésimas.
if jit then jit.off() end
local engine = require("engine")
local lan = require("lan")

local W, H = 640, 480
local BTN = { A = 4, B = 5, Y = 6, X = 7, L1 = 8, R1 = 9, SELECT = 10, START = 11 }
local fonts, sounds
local state = "menu" -- menu|game|pause|roundover|matchover|lanwait|lanjoin|ipedit
local menuItems, menuSel = {}, 1
local TARGETS = { 3, 5, 7, 10 }
local THEMES = {
  { id = "verde", label = "Tapete verde", felt = { 0.10, 0.42, 0.26 },
    dark = { 0.06, 0.28, 0.17 }, rim = { 0.36, 0.22, 0.12 } },
  { id = "rojo", label = "Tapete rojo", felt = { 0.55, 0.14, 0.16 },
    dark = { 0.36, 0.09, 0.11 }, rim = { 0.25, 0.15, 0.10 } },
  { id = "azul", label = "Tapete azul", felt = { 0.13, 0.28, 0.55 },
    dark = { 0.08, 0.18, 0.37 }, rim = { 0.20, 0.16, 0.12 } },
  { id = "madera", label = "Mesa de madera", felt = { 0.55, 0.38, 0.22 },
    dark = { 0.40, 0.26, 0.14 }, rim = { 0.30, 0.19, 0.10 } },
  { id = "negro", label = "Tapete negro", felt = { 0.16, 0.16, 0.19 },
    dark = { 0.10, 0.10, 0.12 }, rim = { 0.45, 0.32, 0.16 } },
}
local DICE_STYLES = {
  { id = "clasico", label = "Dados clásicos", body = { 0.96, 0.94, 0.88 },
    edge = { 0.55, 0.50, 0.42 } },
  { id = "marfil", label = "Dados marfil", body = { 0.93, 0.85, 0.68 },
    edge = { 0.58, 0.46, 0.28 } },
  { id = "negro", label = "Dados negros", body = { 0.13, 0.13, 0.16 },
    edge = { 0.45, 0.45, 0.52 } },
  { id = "rojo", label = "Dados rojos", body = { 0.72, 0.13, 0.14 },
    edge = { 0.42, 0.07, 0.08 } },
}
local SEAT_LABEL = { human = "Humano", ai = "IA", off = "Vacío" }
local opts = {
  seats = { "human", "ai", "off", "off" }, level = "medio", target = 5,
  lanAi = 0, joinIp = "192.168.1.100", theme = "verde",
  diceStyle = "clasico", sound = true,
}
local mode = "local" -- local|lan
local players, activeSeats, order = {}, {}, {}
local round, starterSeat, turnPos, currentSeat = 1, 1, 1, 1
local dice, held, rollsUsed = nil, { false, false, false, false, false }, 0
local cursor, message = 3, ""
local phase = "turn" -- turn|anim|aihold|between
local anim, aiTimer, aiStage, betweenTimer = nil, nil, nil, nil
local pendingStand, hintHeld, hintTimer = false, nil, 0
local roundWinner, matchWinner, readySet = nil, nil, {}
local stats = { wins = { 0, 0, 0, 0 }, draws = 0, matches = 0 }
local diceQueue = {}
local hatPrev, repeatTimer = "c", 0
-- LAN
local lanRole, lanServer, lanConn, lanBuf = nil, nil, nil, ""
local lanClients, lanMySeat = {}, nil
local lanUdp, lanAnnounceTimer, lanDiscovered = nil, 0, {}
local lanMyIp, lanStatus = nil, ""
local lanLobby = { players = 1, ai = 0, target = 5 }
local ipOctets, ipSel, savedSel = { 192, 168, 1, 100 }, 1, 1

local function theme()
  for _, t in ipairs(THEMES) do if t.id == opts.theme then return t end end
  return THEMES[1]
end
local function diceStyle()
  for _, t in ipairs(DICE_STYLES) do
    if t.id == opts.diceStyle then return t end
  end
  return DICE_STYLES[1]
end
local function cycleIn(list, id, dir)
  local i = 1
  for j, t in ipairs(list) do if t.id == id then i = j end end
  return list[(i - 1 + dir) % #list + 1].id
end
local function playerName(seat)
  local p = players[seat]
  if not p then return "Jugador " .. seat end
  if p.type == "ai" then return "IA " .. seat end
  return "Jugador " .. seat
end
local function currentPlayer() return players[currentSeat] end
local function isOwnSeat(seat)
  return mode == "lan" and seat == lanMySeat
end
local function isLocalHumanTurn()
  local p = currentPlayer()
  if not p or p.type ~= "human" then return false end
  if mode == "local" then return true end
  return currentSeat == lanMySeat
end
local function isAiTurn()
  local p = currentPlayer()
  if not p or p.type ~= "ai" then return false end
  return mode == "local" or lanRole == "host"
end
local function nextDie()
  if #diceQueue > 0 then return table.remove(diceQueue, 1) end
  return math.random(1, 6)
end

-- Sonido sintetizado ------------------------------------------------------
local function makeTone(freq, dur, vol)
  local rate = 22050
  local data = love.sound.newSoundData(math.floor(rate * dur), rate, 16, 1)
  for i = 0, data:getSampleCount() - 1 do
    local env = 1 - i / data:getSampleCount()
    data:setSample(i, math.sin(2 * math.pi * freq * i / rate) * vol * env)
  end
  return love.audio.newSource(data, "static")
end
local function makeNoise(dur, vol)
  local rate = 22050
  local data = love.sound.newSoundData(math.floor(rate * dur), rate, 16, 1)
  local last = 0
  for i = 0, data:getSampleCount() - 1 do
    local env = 1 - i / data:getSampleCount()
    last = last * 0.55 + (math.random() * 2 - 1) * 0.45
    data:setSample(i, last * vol * env)
  end
  return love.audio.newSource(data, "static")
end
local function play(name, pitch)
  if opts.sound and sounds and sounds[name] then
    sounds[name]:stop()
    if pitch then sounds[name]:setPitch(pitch) end
    sounds[name]:play()
  end
end

-- Guardado ----------------------------------------------------------------
local function saveSettings()
  local seats = {}
  for i = 1, 4 do
    seats[i] = opts.seats[i] == "human" and "H"
      or opts.seats[i] == "ai" and "A" or "O"
  end
  pcall(function() love.filesystem.write("ajustes.txt", table.concat({
    "seats=" .. table.concat(seats), "level=" .. opts.level,
    "target=" .. opts.target, "lan_ai=" .. opts.lanAi,
    "join_ip=" .. opts.joinIp, "theme=" .. opts.theme,
    "dice_style=" .. opts.diceStyle,
    "sound=" .. (opts.sound and "1" or "0") }, "\n") .. "\n") end)
end
local function saveStats()
  pcall(function() love.filesystem.write("marcador.txt", string.format(
    "%d %d %d %d %d %d\n", stats.wins[1], stats.wins[2], stats.wins[3],
    stats.wins[4], stats.draws, stats.matches)) end)
end
local function loadSettings()
  local content = love.filesystem.read("ajustes.txt")
  if content then
    local kv = {}
    for k, v in content:gmatch("([%w_]+)=([^\n\r]+)") do kv[k] = v end
    if kv.seats and #kv.seats == 4 then
      for i = 1, 4 do
        local c = kv.seats:sub(i, i)
        opts.seats[i] = c == "H" and "human" or c == "A" and "ai" or "off"
      end
    end
    if engine.LEVELS[kv.level] then opts.level = kv.level end
    for _, t in ipairs(TARGETS) do
      if tonumber(kv.target) == t then opts.target = t end
    end
    local la = tonumber(kv.lan_ai)
    if la and la >= 0 and la <= 2 then opts.lanAi = la end
    if kv.join_ip and kv.join_ip:match("^%d+%.%d+%.%d+%.%d+$") then
      opts.joinIp = kv.join_ip
    end
    for _, t in ipairs(THEMES) do
      if t.id == kv.theme then opts.theme = t.id end
    end
    for _, t in ipairs(DICE_STYLES) do
      if t.id == kv.dice_style then opts.diceStyle = t.id end
    end
    if kv.sound == "0" then opts.sound = false end
  end
  local sc = love.filesystem.read("marcador.txt")
  if sc then
    local a, b, c, d, e, f = sc:match("(%d+) (%d+) (%d+) (%d+) (%d+) (%d+)")
    if a then
      stats = { wins = { tonumber(a), tonumber(b), tonumber(c),
        tonumber(d) }, draws = tonumber(e), matches = tonumber(f) }
    end
  end
end

local function saveMatch()
  if mode ~= "local" or state == "matchover" then return end
  local lines = { "v1", "level=" .. opts.level, "target=" .. opts.target,
    "round=" .. round, "starter=" .. starterSeat,
    "turn=" .. currentSeat, "rolls=" .. rollsUsed,
    "dice=" .. (dice and engine.diceToString(dice) or "-----"),
    "held=" .. engine.heldToString(held) }
  for seat = 1, 4 do
    local p = players[seat]
    if p then
      lines[#lines + 1] = string.format("p%d=%s,%d,%s,%d", seat, p.type,
        p.score, p.finalDice and engine.diceToString(p.finalDice) or "-----",
        p.resigned and 1 or 0)
    end
  end
  pcall(function()
    love.filesystem.write("partida.txt", table.concat(lines, "\n") .. "\n")
  end)
end
local function loadSave()
  local content = love.filesystem.read("partida.txt")
  if not content then return nil end
  local kv = {}
  for k, v in content:gmatch("([%w_]+)=([^\n\r]+)") do kv[k] = v end
  if not kv.round then return nil end
  local seats = {}
  for seat = 1, 4 do
    local raw = kv["p" .. seat]
    if raw then
      local typ, score, final, resigned =
        raw:match("^(%a+),(%d+),([1-6-]+),([01])$")
      if typ == "human" or typ == "ai" then
        seats[seat] = { type = typ, score = tonumber(score),
          finalDice = engine.diceFromString(final),
          resigned = resigned == "1" }
      end
    end
  end
  local active = 0
  for _ in pairs(seats) do active = active + 1 end
  if active < 2 then return nil end
  return { kv = kv, seats = seats }
end

-- Flujo de partida ---------------------------------------------------------
local lanBroadcast, lanSendOwn
local function buildOrder()
  order = {}
  local idx = 1
  for i, seat in ipairs(activeSeats) do
    if seat == starterSeat then idx = i end
  end
  for i = 0, #activeSeats - 1 do
    order[#order + 1] = activeSeats[(idx - 1 + i) % #activeSeats + 1]
  end
end
local function setupRound()
  buildOrder()
  turnPos = 1
  for _, seat in ipairs(activeSeats) do
    players[seat].finalDice = nil
    players[seat].finalEval = nil
  end
  roundWinner, readySet = nil, {}
  local function beginTurn()
    -- Salta retirados y quien ya cerró su jugada.
    while turnPos <= #order do
      local seat = order[turnPos]
      if not players[seat].resigned and not players[seat].finalDice then
        currentSeat = seat
        dice, rollsUsed = nil, 0
        held = { false, false, false, false, false }
        cursor, phase, anim, hintHeld = 3, "turn", nil, nil
        if isAiTurn() then
          aiStage, aiTimer = "roll", 0.7
          message = "Tira " .. playerName(seat) .. "…"
        elseif isLocalHumanTurn() then
          message = mode == "local"
            and ("Turno de " .. playerName(seat) .. ": agita el cubilete")
            or "Tu turno: agita el cubilete"
        else
          message = "Turno de " .. playerName(seat) .. "…"
        end
        saveMatch()
        return true
      end
      turnPos = turnPos + 1
    end
    return false
  end
  -- beginTurn se reutiliza al avanzar; se guarda en un upvalue global.
  _G.__cubileteBeginTurn = beginTurn
  state = "game"
  if not beginTurn() then
    -- Todos retirados menos uno o ronda ya cerrada al cargar.
    message = "Ronda sin jugadores"
    state = "roundover"
  end
end
local function beginTurn()
  return _G.__cubileteBeginTurn()
end
local function startMatch(seatTypes, starter)
  players, activeSeats = {}, {}
  for seat = 1, 4 do
    local typ = seatTypes[seat]
    if typ == "human" or typ == "ai" then
      players[seat] = { type = typ, score = 0, resigned = false }
      activeSeats[#activeSeats + 1] = seat
    end
  end
  round, starterSeat = 1, starter or activeSeats[1]
  matchWinner = nil
  setupRound()
end
local function bestTargetScore(forSeat)
  local best = nil
  for _, seat in ipairs(activeSeats) do
    local p = players[seat]
    if seat ~= forSeat and p.finalEval then
      if not best or p.finalEval.score > best then best = p.finalEval.score end
    end
  end
  return best
end
local function startAnim()
  anim = { t = 0, dur = 0.9, nextClick = 0 }
  phase = "anim"
  play("rattle", 0.9 + math.random() * 0.25)
end
local function doRoll(source)
  if rollsUsed >= 3 then return false end
  if rollsUsed == 0 then held = { false, false, false, false, false } end
  dice = engine.roll(dice, held, nextDie)
  rollsUsed = rollsUsed + 1
  hintHeld = nil
  startAnim()
  message = playerName(currentSeat) .. " tira…"
  if mode == "lan" and source ~= "remote" then
    lanBroadcast(lan.encodeRoll(round, currentSeat, rollsUsed,
      engine.diceToString(dice), engine.heldToString(held)))
  end
  saveMatch()
  return true
end
local finishRound
local function advanceAfterStand()
  turnPos = turnPos + 1
  if not beginTurn() then finishRound() end
end
local function doStand(source)
  local p = currentPlayer()
  if not p or not dice or rollsUsed < 1 or p.finalDice then return false end
  p.finalDice = { dice[1], dice[2], dice[3], dice[4], dice[5] }
  p.finalEval = engine.evaluate(dice)
  message = playerName(currentSeat) .. ": " .. p.finalEval.detail
  play("stand")
  if mode == "lan" and source ~= "remote" then
    lanBroadcast(lan.encodeStand(round, currentSeat,
      engine.diceToString(dice)))
  end
  phase, betweenTimer = "between", 0.85
  saveMatch()
  return true
end
function finishRound()
  local bestScore, winners = nil, {}
  for _, seat in ipairs(activeSeats) do
    local p = players[seat]
    if p.finalEval and not p.resigned then
      if not bestScore or p.finalEval.score > bestScore then
        bestScore, winners = p.finalEval.score, { seat }
      elseif p.finalEval.score == bestScore then
        winners[#winners + 1] = seat
      end
    end
  end
  readySet = {}
  if #winners == 1 then
    roundWinner = winners[1]
    players[roundWinner].score = players[roundWinner].score + 1
    stats.wins[roundWinner] = stats.wins[roundWinner] + 1
    message = "Ronda para " .. playerName(roundWinner) .. " con "
      .. players[roundWinner].finalEval.detail:lower()
    if players[roundWinner].score >= opts.target then
      matchWinner = roundWinner
      stats.matches = stats.matches + 1
      state = "matchover"
      message = "¡Partida para " .. playerName(matchWinner) .. "!"
      if mode == "local" then love.filesystem.remove("partida.txt") end
    else
      state = "roundover"
    end
  else
    roundWinner = nil
    stats.draws = stats.draws + 1
    message = "Ronda empatada: nadie suma"
    state = "roundover"
  end
  saveStats()
  if state == "roundover" then saveMatch() end
  play(matchWinner and "win" or "round")
end
local function nextRoundOrRematch()
  -- Quien abre rota entre asientos activos no retirados.
  local alive = {}
  for _, seat in ipairs(activeSeats) do
    if not players[seat].resigned then alive[#alive + 1] = seat end
  end
  if #alive < 2 then
    matchWinner = alive[1]
    state = "matchover"
    return
  end
  local idx = 1
  for i, seat in ipairs(alive) do if seat == starterSeat then idx = i end end
  starterSeat = alive[idx % #alive + 1]
  if matchWinner then
    for _, seat in ipairs(activeSeats) do players[seat].score = 0 end
    round, matchWinner = 1, nil
  else
    round = round + 1
  end
  setupRound()
end
local function checkReady()
  if state ~= "roundover" and state ~= "matchover" then return end
  for _, seat in ipairs(activeSeats) do
    local p = players[seat]
    if p.type == "human" and not p.resigned and not readySet[seat] then
      return
    end
  end
  nextRoundOrRematch()
end
local function pressNext()
  if mode == "local" then
    nextRoundOrRematch()
    return
  end
  if lanMySeat and not readySet[lanMySeat] then
    readySet[lanMySeat] = true
    lanBroadcast("NEXT player=" .. lanMySeat)
    message = "Esperando a los demás…"
    play("click")
    checkReady()
  end
end
local function applyResign(seat, source)
  local p = players[seat]
  if not p or p.resigned then return end
  p.resigned = true
  p.finalDice, p.finalEval = nil, nil
  message = playerName(seat) .. " se retira"
  if mode == "lan" and source ~= "remote" then
    lanBroadcast("RESIGN player=" .. seat)
  end
  local alive = {}
  for _, s in ipairs(activeSeats) do
    if not players[s].resigned then alive[#alive + 1] = s end
  end
  if #alive <= 1 then
    matchWinner = alive[1]
    state = "matchover"
    message = matchWinner
      and ("¡Partida para " .. playerName(matchWinner) .. "!")
      or "Partida abandonada"
    if mode == "local" then love.filesystem.remove("partida.txt") end
    return
  end
  if state == "game" and seat == currentSeat and phase ~= "anim" then
    advanceAfterStand()
  elseif state == "roundover" or state == "matchover" then
    checkReady()
  end
  saveMatch()
end

-- IA -----------------------------------------------------------------------
local function aiAct()
  if not isAiTurn() or state ~= "game" then return end
  if rollsUsed == 0 then
    doRoll("ai")
    return
  end
  local target = bestTargetScore(currentSeat)
  local newHeld, stand = engine.chooseHold(dice, 3 - rollsUsed,
    opts.level, target)
  held = newHeld
  if stand or rollsUsed >= 3 then
    aiStage, aiTimer = "stand", 0.55
    phase = "aihold"
    message = playerName(currentSeat) .. " se planta con "
      .. engine.evaluate(dice).detail:lower()
  else
    aiStage, aiTimer = "reroll", 0.6
    phase = "aihold"
    message = playerName(currentSeat) .. " aparta dados…"
  end
  play("hold")
end

-- Menú ---------------------------------------------------------------------
local function buildMenu()
  menuItems = {}
  if loadSave() then
    menuItems[#menuItems + 1] = { label = "Continuar partida", action = "continue" }
  end
  menuItems[#menuItems + 1] = { label = "Jugar en esta consola", action = "play" }
  menuItems[#menuItems + 1] = { label = "LAN: crear mesa (hasta 4)", action = "lancreate" }
  menuItems[#menuItems + 1] = { label = "LAN: unirse a una mesa", action = "lanjoin" }
  for seat = 1, 4 do
    menuItems[#menuItems + 1] = {
      label = "Asiento " .. seat .. ": " .. SEAT_LABEL[opts.seats[seat]],
      action = "seat" .. seat }
  end
  menuItems[#menuItems + 1] = { label = "Nivel IA: "
    .. engine.LEVELS[opts.level].label, action = "level" }
  menuItems[#menuItems + 1] = { label = "Rondas para ganar: " .. opts.target,
    action = "target" }
  menuItems[#menuItems + 1] = { label = "IA de relleno en LAN: " .. opts.lanAi,
    action = "lanai" }
  menuItems[#menuItems + 1] = { label = "Tapete: " .. theme().label, action = "theme" }
  menuItems[#menuItems + 1] = { label = "Dados: " .. diceStyle().label, action = "dicestyle" }
  menuItems[#menuItems + 1] = { label = "Sonido: " .. (opts.sound and "sí" or "no"),
    action = "sound" }
  menuItems[#menuItems + 1] = { label = "Marcador histórico: "
    .. table.concat(stats.wins, " · ") .. " (empates " .. stats.draws .. ")",
    action = "stats" }
  menuItems[#menuItems + 1] = { label = "Salir", action = "quit" }
  menuSel = math.max(1, math.min(menuSel, #menuItems))
end
local function cycleLevel(dir)
  local i = 1
  for j, l in ipairs(engine.LEVEL_ORDER) do if l == opts.level then i = j end end
  opts.level = engine.LEVEL_ORDER[(i - 1 + dir) % #engine.LEVEL_ORDER + 1]
end
local function cycleSeat(seat, dir)
  local orderSeat = { "human", "ai", "off" }
  local i = 1
  for j, t in ipairs(orderSeat) do if t == opts.seats[seat] then i = j end end
  opts.seats[seat] = orderSeat[(i - 1 + dir) % 3 + 1]
end
local lanCreate, lanJoinScreen
local function menuAdjust(dir)
  local item = menuItems[menuSel]
  if not item then return end
  local a = item.action
  if a:match("^seat") then cycleSeat(tonumber(a:sub(5)), dir)
  elseif a == "level" then cycleLevel(dir)
  elseif a == "target" then
    local i = 1
    for j, t in ipairs(TARGETS) do if t == opts.target then i = j end end
    opts.target = TARGETS[(i - 1 + dir) % #TARGETS + 1]
  elseif a == "lanai" then opts.lanAi = (opts.lanAi + dir) % 3
  elseif a == "theme" then opts.theme = cycleIn(THEMES, opts.theme, dir)
  elseif a == "dicestyle" then
    opts.diceStyle = cycleIn(DICE_STYLES, opts.diceStyle, dir)
  elseif a == "sound" then opts.sound = not opts.sound
  else return end
  saveSettings(); buildMenu(); play("click")
end
local function startLocal(fromSave)
  mode, lanMySeat = "local", nil
  if fromSave then
    local kv = fromSave.kv
    opts.level = engine.LEVELS[kv.level] and kv.level or opts.level
    opts.target = tonumber(kv.target) or opts.target
    local types = {}
    for seat, data in pairs(fromSave.seats) do types[seat] = data.type end
    startMatch(types, tonumber(kv.starter) or 1)
    round = tonumber(kv.round) or 1
    for seat, data in pairs(fromSave.seats) do
      players[seat].score = data.score
      players[seat].resigned = data.resigned
      players[seat].finalDice = data.finalDice
      if data.finalDice then
        players[seat].finalEval = engine.evaluate(data.finalDice)
      end
    end
    -- Recoloca el turno guardado dentro del orden de la ronda.
    local turnSeat = tonumber(kv.turn)
    for i, seat in ipairs(order) do
      if seat == turnSeat then turnPos = i end
    end
    currentSeat = turnSeat or currentSeat
    dice = engine.diceFromString(kv.dice)
    held = engine.heldFromString(kv.held)
      or { false, false, false, false, false }
    rollsUsed = tonumber(kv.rolls) or 0
    phase, anim = "turn", nil
    if isAiTurn() then aiStage, aiTimer = rollsUsed == 0 and "roll" or "decide", 0.7 end
    message = "Partida recuperada: ronda " .. round
    state = "game"
  else
    local active, humans = 0, 0
    for seat = 1, 4 do
      if opts.seats[seat] ~= "off" then active = active + 1 end
      if opts.seats[seat] == "human" then humans = humans + 1 end
    end
    if active < 2 then
      message = "Hacen falta al menos dos asientos ocupados"
      play("error"); return
    end
    if humans < 1 then
      message = "Deja al menos un asiento humano"
      play("error"); return
    end
    local types = {}
    for seat = 1, 4 do types[seat] = opts.seats[seat] end
    local first = 1
    for seat = 1, 4 do if types[seat] ~= "off" then first = seat; break end end
    startMatch(types, first)
  end
end
local function menuActivate()
  local item = menuItems[menuSel]
  if not item then return end
  play("click")
  local a = item.action
  if a == "continue" then startLocal(loadSave())
  elseif a == "play" then startLocal(nil)
  elseif a == "lancreate" then lanCreate()
  elseif a == "lanjoin" then lanJoinScreen()
  elseif a == "stats" then
    stats = { wins = { 0, 0, 0, 0 }, draws = 0, matches = 0 }
    saveStats(); buildMenu(); message = "Marcador histórico a cero"
  elseif a == "quit" then love.event.quit()
  else menuAdjust(1) end
end

-- LAN ----------------------------------------------------------------------
local function lanClose()
  if lanConn then pcall(function() lanConn:close() end) end
  if lanServer then pcall(function() lanServer:close() end) end
  if lanUdp then pcall(function() lanUdp:close() end) end
  for _, c in ipairs(lanClients) do
    pcall(function() c.conn:close() end)
  end
  lanConn, lanServer, lanUdp, lanRole, lanBuf = nil, nil, nil, nil, ""
  lanClients, lanDiscovered, lanMySeat = {}, {}, nil
end
local function lanHumanCount()
  if lanRole == "host" then return 1 + #lanClients end
  return lanLobby.players
end
local function lanAiCount()
  local humans = lanHumanCount()
  return math.min(opts.lanAi, math.max(0, 4 - humans))
end
local function lanSendLobby()
  if lanRole ~= "host" then return end
  lanLobby = { players = lanHumanCount(), ai = lanAiCount(),
    target = opts.target }
  local line = string.format("LOBBY players=%d ai=%d target=%d",
    lanLobby.players, lanLobby.ai, lanLobby.target)
  for _, c in ipairs(lanClients) do
    pcall(function() c.conn:send(line .. "\n") end)
  end
end
function lanBroadcast(line)
  if mode ~= "lan" then return end
  if lanRole == "host" then
    for _, c in ipairs(lanClients) do
      pcall(function() c.conn:send(line .. "\n") end)
    end
  elseif lanConn then
    pcall(function() lanConn:send(line .. "\n") end)
  end
end
local function lanRelay(line, exceptSeat)
  if lanRole ~= "host" then return end
  for _, c in ipairs(lanClients) do
    if c.seat ~= exceptSeat then
      pcall(function() c.conn:send(line .. "\n") end)
    end
  end
end
function lanCreate()
  lanClose()
  mode = "lan"
  local socket = lan.socket()
  if not socket then
    lanStatus = "Sin LuaSocket en este runtime"; state = "lanwait"; return
  end
  lanMyIp = lan.localIp()
  local server, err = socket.bind("*", lan.TCP_PORT)
  if not server then
    lanStatus = "No se pudo abrir el puerto: " .. tostring(err)
    state = "lanwait"; return
  end
  server:settimeout(0)
  lanServer, lanRole, lanMySeat = server, "host", 1
  local udp = socket.udp()
  if udp then
    pcall(function() udp:setoption("broadcast", true) end)
    udp:settimeout(0); lanUdp = udp
  end
  lanAnnounceTimer = 0
  lanLobby = { players = 1, ai = lanAiCount(), target = opts.target }
  print("[cubilete] LAN host ip=" .. tostring(lanMyIp)
    .. " target=" .. opts.target)
  lanStatus = "Esperando jugadores…"
  state = "lanwait"
end
function lanJoinScreen(keepDiscovery)
  if not keepDiscovery then lanClose() end
  mode = "lan"
  local socket = lan.socket()
  if socket and not lanUdp then
    local udp = socket.udp()
    if udp then
      pcall(function() udp:setoption("reuseaddr", true) end)
      if udp:setsockname("*", lan.UDP_PORT) then
        udp:settimeout(0); lanUdp = udp
      else udp:close() end
    end
  end
  lanMyIp = lan.localIp()
  savedSel = 1
  state = "lanjoin"
end
local function lanConnect(ip, port)
  local socket = lan.socket()
  if not socket then return end
  local conn, cerr = socket.connect(ip, port or lan.TCP_PORT)
  print("[cubilete] LAN connect " .. ip .. " -> " .. tostring(conn)
    .. " " .. tostring(cerr))
  if not conn then lanStatus = "Sin respuesta en " .. ip; play("error"); return end
  conn:settimeout(0)
  if lanUdp then pcall(function() lanUdp:close() end); lanUdp = nil end
  lanConn, lanRole, lanBuf = conn, "guest", ""
  opts.joinIp = ip
  saveSettings()
  pcall(function() lanConn:send("HELLO 1\n") end)
  lanLobby = { players = 2, ai = 0, target = opts.target }
  lanStatus = "Conectado, esperando a que el anfitrión empiece…"
  state = "lanwait"
end
local function lanJoinActivate()
  local n = #lanDiscovered
  if savedSel <= n then
    local d = lanDiscovered[savedSel]
    lanConnect(d.ip, d.port)
  elseif savedSel == n + 1 then
    lanConnect(opts.joinIp, lan.TCP_PORT)
  else
    ipOctets = {}
    for octet in opts.joinIp:gmatch("%d+") do
      ipOctets[#ipOctets + 1] = tonumber(octet)
    end
    while #ipOctets < 4 do ipOctets[#ipOctets + 1] = 0 end
    ipSel = 1
    state = "ipedit"
  end
end
local function lanStartMatch()
  if lanRole ~= "host" then return end
  local humans, ai = lanHumanCount(), lanAiCount()
  if humans + ai < 2 then
    lanStatus = "Hacen falta al menos dos jugadores (o añade IA con L/R)"
    play("error"); return
  end
  local types, seats = {}, {}
  for seat = 1, humans do types[seat] = "human"; seats[#seats + 1] = "H" end
  for seat = humans + 1, humans + ai do
    types[seat] = "ai"; seats[#seats + 1] = "A"
  end
  local seatsStr = table.concat(seats)
  for _, c in ipairs(lanClients) do
    pcall(function()
      c.conn:send(string.format("START you=%d target=%d starter=1 seats=%s\n",
        c.seat, opts.target, seatsStr))
    end)
  end
  if lanUdp then pcall(function() lanUdp:close() end); lanUdp = nil end
  if lanServer then pcall(function() lanServer:close() end); lanServer = nil end
  startMatch(types, 1)
  message = "Mesa LAN de " .. (humans + ai) .. ". " .. message
end
local function applyRemoteRoll(msg)
  if state ~= "game" or msg.round ~= round or msg.player ~= currentSeat
    or msg.n ~= rollsUsed + 1 or phase == "anim" then
    message = "Tirada rival inválida; conexión cortada"
    lanClose(); state = "matchover"; matchWinner = nil
    return false
  end
  local newDice = engine.diceFromString(msg.dice)
  local newHeld = engine.heldFromString(msg.held)
  if not newDice or not newHeld then return false end
  if msg.n == 1 then
    if msg.held ~= "00000" then return false end
  else
    for i = 1, 5 do
      if newHeld[i] and dice and newDice[i] ~= dice[i] then
        message = "Dado apartado cambiado; conexión cortada"
        lanClose(); state = "matchover"; matchWinner = nil
        return false
      end
    end
  end
  dice, held, rollsUsed = newDice, newHeld, msg.n
  startAnim()
  message = playerName(currentSeat) .. " tira…"
  return true
end
local function applyRemoteStand(msg)
  if msg.round ~= round or msg.player ~= currentSeat then return false end
  if phase == "anim" then pendingStand = true; return true end
  if not dice or msg.dice ~= engine.diceToString(dice) then
    message = "Jugada rival no cuadra; conexión cortada"
    lanClose(); state = "matchover"; matchWinner = nil
    return false
  end
  return doStand("remote")
end
local function lanHandle(msg, fromSeat)
  if msg.type == "lobby" and lanRole == "guest" then
    lanLobby = { players = msg.players, ai = msg.ai, target = msg.target }
    opts.target = msg.target
    lanStatus = "En la mesa: " .. msg.players .. " humanos"
      .. (msg.ai > 0 and (" + " .. msg.ai .. " IA") or "")
      .. ". Esperando al anfitrión…"
  elseif msg.type == "start" and lanRole == "guest" then
    lanMySeat, opts.target = msg.you, msg.target
    local types = {}
    for seat = 1, #msg.seats do
      types[seat] = msg.seats:sub(seat, seat) == "A" and "ai" or "human"
    end
    startMatch(types, msg.starter)
    message = "Mesa LAN: eres el asiento " .. msg.you .. ". " .. message
  elseif msg.type == "roll" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    if applyRemoteRoll(msg) and lanRole == "host" then
      lanRelay(lan.encodeRoll(msg.round, msg.player, msg.n, msg.dice,
        msg.held), fromSeat)
    end
  elseif msg.type == "stand" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    if applyRemoteStand(msg) and lanRole == "host" then
      lanRelay(lan.encodeStand(msg.round, msg.player, msg.dice), fromSeat)
    end
  elseif msg.type == "next" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    readySet[msg.player] = true
    if lanRole == "host" then lanRelay("NEXT player=" .. msg.player, fromSeat) end
    message = playerName(msg.player) .. " quiere seguir"
    checkReady()
  elseif msg.type == "resign" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    if lanRole == "host" then lanRelay("RESIGN player=" .. msg.player, fromSeat) end
    applyResign(msg.player, "remote")
  end
end
local function lanPoll(dt)
  if lanRole == "host" and lanServer then
    lanAnnounceTimer = lanAnnounceTimer - dt
    if lanAnnounceTimer <= 0 and lanUdp and lanMyIp then
      lanAnnounceTimer = 1
      local packet = lan.encodeAnnounce(lanMyIp, lan.TCP_PORT, opts.target,
        lanHumanCount())
      lanUdp:sendto(packet, "255.255.255.255", lan.UDP_PORT)
      lanUdp:sendto(packet, lan.broadcastOf(lanMyIp), lan.UDP_PORT)
    end
    local conn = lanServer:accept()
    if conn then
      conn:settimeout(0)
      if lanHumanCount() >= 4 then
        pcall(function() conn:close() end)
      else
        local seat = lanHumanCount() + 1
        lanClients[#lanClients + 1] = { conn = conn, buf = "", seat = seat }
        print("[cubilete] LAN guest seat=" .. seat)
        lanSendLobby()
        play("click")
      end
    end
  end
  if state == "lanjoin" and lanUdp then
    for _ = 1, 16 do
      local data = lanUdp:receivefrom()
      if not data then break end
      local ann = lan.decodeAnnounce(data)
      if ann and ann.ip ~= lanMyIp then
        local found = nil
        for _, d in ipairs(lanDiscovered) do
          if d.ip == ann.ip and d.port == ann.port then found = d end
        end
        if found then
          found.seen, found.target, found.players =
            love.timer.getTime(), ann.target, ann.players
        else
          lanDiscovered[#lanDiscovered + 1] = { ip = ann.ip, port = ann.port,
            target = ann.target, players = ann.players,
            seen = love.timer.getTime() }
          play("click")
        end
      end
    end
    local now = love.timer.getTime()
    for i = #lanDiscovered, 1, -1 do
      if now - lanDiscovered[i].seen > 4 then table.remove(lanDiscovered, i) end
    end
  end
  -- Invitado: mensajes del anfitrión.
  if lanRole == "guest" and lanConn then
    for _ = 1, 32 do
      local data, err, partial = lanConn:receive(1024)
      local chunk = data or partial
      if chunk and #chunk > 0 then
        lanBuf = lanBuf .. chunk
        while true do
          local nl = lanBuf:find("\n", 1, true)
          if not nl then break end
          local line = lanBuf:sub(1, nl - 1)
          lanBuf = lanBuf:sub(nl + 1)
          local msg = lan.decodeLine(line)
          if msg then lanHandle(msg, nil) end
          if not lanConn then break end
        end
      end
      if err == "closed" then
        if state == "game" or state == "pause"
          or state == "roundover" then
          message = "El anfitrión se ha desconectado"
          state, matchWinner = "matchover", nil
        elseif state == "lanwait" then
          lanStatus = "Conexión cerrada por el anfitrión"
        end
        lanConn = nil
        break
      elseif not data then break end
    end
  end
  -- Anfitrión: mensajes de cada invitado.
  if lanRole == "host" then
    for i = #lanClients, 1, -1 do
      local client = lanClients[i]
      for _ = 1, 32 do
        local data, err, partial = client.conn:receive(1024)
        local chunk = data or partial
        if chunk and #chunk > 0 then
          client.buf = client.buf .. chunk
          while true do
            local nl = client.buf:find("\n", 1, true)
            if not nl then break end
            local line = client.buf:sub(1, nl - 1)
            client.buf = client.buf:sub(nl + 1)
            local msg = lan.decodeLine(line)
            if msg and msg.type ~= "hello" then lanHandle(msg, client.seat) end
          end
        end
        if err == "closed" then
          local seat = client.seat
          table.remove(lanClients, i)
          pcall(function() client.conn:close() end)
          if state == "lanwait" then
            -- Reasigna asientos de la sala por orden de llegada.
            for j, c in ipairs(lanClients) do c.seat = j + 1 end
            lanSendLobby()
          elseif state == "game" or state == "pause"
            or state == "roundover" then
            lanRelay("RESIGN player=" .. seat, seat)
            applyResign(seat, "remote")
          end
          break
        elseif not data then break end
      end
    end
  end
end

-- Entrada ------------------------------------------------------------------
local function humanCanAct()
  return state == "game" and phase == "turn" and isLocalHumanTurn()
end
local function pressA()
  if state == "menu" then menuActivate()
  elseif state == "pause" then
    if mode == "lan" then
      if lanMySeat then applyResign(lanMySeat, "local") end
      lanClose()
    end
    mode = "local"; state = "menu"; buildMenu()
  elseif state == "roundover" or state == "matchover" then
    if mode == "lan" and not lanConn and lanRole ~= "host" then
      mode = "local"; state = "menu"; buildMenu()
    else pressNext() end
  elseif state == "lanwait" then
    if lanRole == "host" then lanStartMatch() end
  elseif state == "lanjoin" then lanJoinActivate()
  elseif state == "ipedit" then
    opts.joinIp = table.concat(ipOctets, ".")
    saveSettings(); lanJoinScreen(true)
  elseif humanCanAct() then
    if rollsUsed == 0 then
      doRoll("local")
    else
      held[cursor] = not held[cursor]
      hintHeld = nil
      play("hold", held[cursor] and 1.2 or 0.8)
      saveMatch()
    end
  end
end
local function pressB()
  if state == "pause" then state = "game"; play("click")
  elseif state == "roundover" or state == "matchover" then
    if mode == "lan" then lanClose() end
    mode = "local"; state = "menu"; buildMenu()
  elseif state == "lanwait" or state == "lanjoin" then
    lanClose(); mode = "local"; state = "menu"; buildMenu()
  elseif state == "ipedit" then lanJoinScreen(true)
  elseif state == "game" then state = "pause"; play("click") end
end
local function pressX()
  if state == "pause" then
    if mode == "lan" and lanMySeat then
      applyResign(lanMySeat, "local")
      if state == "pause" then state = "game" end
    elseif mode == "local" then
      -- Reinicia la partida local con los mismos asientos.
      local types = {}
      for seat = 1, 4 do
        types[seat] = players[seat] and players[seat].type or "off"
      end
      startMatch(types, activeSeats[1])
    end
    return
  end
  if not humanCanAct() then return end
  if rollsUsed >= 3 then
    play("error"); message = "Ya has usado las tres tiradas"
  elseif rollsUsed > 0 and held[1] and held[2] and held[3]
    and held[4] and held[5] then
    play("error"); message = "Están todos apartados: plántate con Y"
  else
    doRoll("local")
  end
end
local function pressY()
  if humanCanAct() and rollsUsed >= 1 then
    doStand("local")
  end
end
local function pressL1()
  if state == "menu" then menuAdjust(-1); return end
  if state == "lanwait" and lanRole == "host" then
    opts.lanAi = (opts.lanAi + 2) % 3
    saveSettings(); lanSendLobby(); play("click"); return
  end
  if humanCanAct() and mode == "local" and rollsUsed >= 1
    and rollsUsed < 3 then
    local newHeld, stand = engine.chooseHold(dice, 3 - rollsUsed,
      "dificil", bestTargetScore(currentSeat))
    hintHeld, hintTimer = newHeld, 3
    message = stand and "Pista: yo me plantaba con esto"
      or "Pista: aparta los dados marcados en verde"
    play("click")
  end
end
local function pressR1()
  if state == "menu" then menuAdjust(1); return end
  if state == "lanwait" and lanRole == "host" then
    opts.lanAi = (opts.lanAi + 1) % 3
    saveSettings(); lanSendLobby(); play("click")
  end
end
local function moveCursor(df, dr)
  if state == "menu" then
    if dr ~= 0 then
      menuSel = (menuSel - 1 + dr) % #menuItems + 1; play("click")
    elseif df ~= 0 then menuAdjust(df) end
    return
  end
  if state == "lanjoin" then
    if dr ~= 0 then
      savedSel = (savedSel - 1 + dr) % (#lanDiscovered + 2) + 1
      play("click")
    end
    return
  end
  if state == "ipedit" then
    if df ~= 0 then ipSel = (ipSel - 1 + df) % 4 + 1; play("click")
    elseif dr ~= 0 then
      ipOctets[ipSel] = (ipOctets[ipSel] - dr) % 256; play("click")
    end
    return
  end
  if state == "game" and df ~= 0 then
    cursor = math.max(1, math.min(5, cursor + df))
    play("click", 1.4)
  end
end

function love.load()
  fonts = {
    title = love.graphics.newFont(34), big = love.graphics.newFont(21),
    mid = love.graphics.newFont(16), small = love.graphics.newFont(13),
    tiny = love.graphics.newFont(11), die = love.graphics.newFont(30),
    dieSmall = love.graphics.newFont(17),
  }
  local ok, snd = pcall(function() return {
    click = makeTone(660, 0.05, 0.20), hold = makeTone(440, 0.07, 0.25),
    error = makeTone(160, 0.12, 0.25), stand = makeTone(523, 0.14, 0.28),
    round = makeTone(659, 0.22, 0.28), win = makeTone(784, 0.4, 0.3),
    rattle = makeNoise(0.16, 0.5), clack = makeNoise(0.05, 0.65),
    thock = makeNoise(0.09, 0.8) } end)
  sounds = ok and snd or {}
  math.randomseed(os.time() + math.floor(love.timer.getTime() * 1000) % 100000)
  loadSettings()
  buildMenu()
  print("[cubilete] v1 cargado joinIp=" .. opts.joinIp
    .. " saveDir=" .. love.filesystem.getSaveDirectory())
end
function love.joystickpressed(joystick, button)
  print(string.format("[cubilete] boton raw=%d estado=%s", button, state))
  if button == BTN.A then pressA()
  elseif button == BTN.B then pressB()
  elseif button == BTN.X then pressX()
  elseif button == BTN.Y then pressY()
  elseif button == BTN.L1 then pressL1()
  elseif button == BTN.R1 then pressR1()
  elseif button == BTN.START then
    local joy = love.joystick.getJoysticks()[1]
    if joy and joy:isDown(BTN.SELECT) then love.event.quit()
    elseif state == "game" then state = "pause"; play("click")
    elseif state == "pause" then state = "game"; play("click") end
  end
end
function love.joystickreleased() end
function love.keypressed(key)
  if key == "left" then moveCursor(-1, 0)
  elseif key == "right" then moveCursor(1, 0)
  elseif key == "up" then moveCursor(0, -1)
  elseif key == "down" then moveCursor(0, 1)
  elseif key == "return" or key == "space" then pressA()
  elseif key == "escape" then pressB()
  elseif key == "x" then pressX()
  elseif key == "y" then pressY()
  elseif key == "q" then pressL1()
  elseif key == "e" then pressR1()
  elseif key == "p" then
    if state == "game" then state = "pause"
    elseif state == "pause" then state = "game" end
  end
end
function love.update(dt)
  local joy = love.joystick.getJoysticks()[1]
  if joy then
    if joy:isDown(BTN.SELECT) and joy:isDown(BTN.START) then
      love.event.quit(); return
    end
    local hat = joy:getHatCount() > 0 and joy:getHat(1) or "c"
    local ax = joy:getAxisCount() >= 1 and joy:getAxis(1) or 0
    local ay = joy:getAxisCount() >= 2 and joy:getAxis(2) or 0
    local df, dr = 0, 0
    if hat:find("l") or ax < -0.5 then df = -1 end
    if hat:find("r") or ax > 0.5 then df = 1 end
    if hat:find("u") or ay < -0.5 then dr = -1 end
    if hat:find("d") or ay > 0.5 then dr = 1 end
    local key = df .. "," .. dr
    if df == 0 and dr == 0 then hatPrev, repeatTimer = "c", 0
    elseif key ~= hatPrev then
      hatPrev, repeatTimer = key, 0.35; moveCursor(df, dr)
    else
      repeatTimer = repeatTimer - dt
      if repeatTimer <= 0 then repeatTimer = 0.14; moveCursor(df, dr) end
    end
  end
  if hintTimer > 0 then
    hintTimer = hintTimer - dt
    if hintTimer <= 0 then hintHeld = nil end
  end
  if state == "game" then
    if phase == "anim" and anim then
      anim.t = anim.t + dt
      anim.nextClick = anim.nextClick - dt
      if anim.nextClick <= 0 and anim.t < anim.dur * 0.8 then
        anim.nextClick = 0.07 + math.random() * 0.06
        play("clack", 0.8 + math.random() * 0.7)
      end
      if anim.t >= anim.dur then
        anim, phase = nil, "turn"
        play("thock", 0.9)
        local ev = engine.evaluate(dice)
        message = playerName(currentSeat) .. ": " .. ev.detail
          .. (rollsUsed < 3 and " · quedan " .. (3 - rollsUsed)
            .. " tiradas" or "")
        saveMatch()
        if pendingStand then
          pendingStand = false
          doStand("remote")
        elseif rollsUsed >= 3 and (isLocalHumanTurn() or isAiTurn()) then
          aiStage, aiTimer = "stand", 0.7
          phase = "aihold"
        elseif isAiTurn() then
          aiStage, aiTimer = "decide", 0.65
        end
      end
    elseif phase == "between" and betweenTimer then
      betweenTimer = betweenTimer - dt
      if betweenTimer <= 0 then
        betweenTimer = nil
        advanceAfterStand()
      end
    elseif aiTimer then
      aiTimer = aiTimer - dt
      if aiTimer <= 0 then
        aiTimer = nil
        if aiStage == "stand" then
          phase = "turn"
          doStand(isAiTurn() and "ai" or "local")
        elseif aiStage == "reroll" then
          phase = "turn"
          doRoll("ai")
        else
          phase = "turn"
          aiAct()
        end
      end
    end
  end
  lanPoll(dt)
end

-- Dibujo -------------------------------------------------------------------
local FACE_INK = {
  { 0.10, 0.10, 0.12 }, -- negra
  { 0.78, 0.12, 0.12 }, -- roja
  { 0.12, 0.20, 0.55 }, -- J
  { 0.45, 0.16, 0.55 }, -- Q
  { 0.10, 0.10, 0.12 }, -- K
  { 0.78, 0.12, 0.12 }, -- As
}
local function drawDie(x, y, size, value, optsDraw)
  optsDraw = optsDraw or {}
  local st = diceStyle()
  local rot = optsDraw.rot or 0
  love.graphics.push()
  love.graphics.translate(x + size / 2, y + size / 2)
  love.graphics.rotate(rot)
  love.graphics.setColor(0, 0, 0, 0.30)
  love.graphics.rectangle("fill", -size / 2 + 3, -size / 2 + 5, size, size,
    size * 0.16, size * 0.16)
  love.graphics.setColor(st.body)
  love.graphics.rectangle("fill", -size / 2, -size / 2, size, size,
    size * 0.16, size * 0.16)
  love.graphics.setColor(st.edge)
  love.graphics.setLineWidth(math.max(1, size * 0.035))
  love.graphics.rectangle("line", -size / 2, -size / 2, size, size,
    size * 0.16, size * 0.16)
  love.graphics.setLineWidth(1)
  if value then
    local ink = FACE_INK[value]
    if st.id == "negro" or st.id == "rojo" then
      ink = (value == 2 or value == 6) and { 1, 0.85, 0.45 }
        or { 0.96, 0.94, 0.88 }
      if value == 1 then ink = { 0.75, 0.78, 0.85 } end
    end
    love.graphics.setColor(ink)
    local font = size >= 56 and fonts.die or fonts.dieSmall
    love.graphics.setFont(font)
    local label = engine.FACES[value].short
    love.graphics.printf(label, -size / 2, -font:getHeight() / 2
      - (size >= 56 and 7 or 0), size, "center")
    if size >= 56 then
      love.graphics.setFont(fonts.tiny)
      love.graphics.printf(engine.FACES[value].name, -size / 2,
        size / 2 - 20, size, "center")
    end
    -- Puntos decorativos en las esquinas, como un dado de verdad.
    love.graphics.setColor(ink[1], ink[2], ink[3], 0.55)
    local r = math.max(1.5, size * 0.035)
    local o = size * 0.36
    love.graphics.circle("fill", -o, -o, r)
    love.graphics.circle("fill", o, o, r)
  else
    love.graphics.setColor(0.55, 0.52, 0.45)
    love.graphics.setFont(size >= 56 and fonts.die or fonts.dieSmall)
    love.graphics.printf("?", -size / 2, -14, size, "center")
  end
  love.graphics.pop()
end
local function drawCup(cx, cy, scale, rot, alpha)
  love.graphics.push()
  love.graphics.translate(cx, cy)
  love.graphics.rotate(rot or 0)
  love.graphics.scale(scale or 1, scale or 1)
  -- Cubilete de cuero: boca arriba, cuerpo troncocónico.
  love.graphics.setColor(0.30, 0.17, 0.09, alpha or 1)
  love.graphics.polygon("fill", -46, -34, 46, -34, 34, 42, -34, 42)
  love.graphics.setColor(0.42, 0.25, 0.13, alpha or 1)
  love.graphics.polygon("fill", -46, -34, 46, -34, 40, 6, -40, 6)
  love.graphics.setColor(0.16, 0.09, 0.05, alpha or 1)
  love.graphics.ellipse("fill", 0, -34, 46, 11)
  love.graphics.setColor(0.55, 0.36, 0.18, alpha or 1)
  love.graphics.setLineWidth(4)
  love.graphics.ellipse("line", 0, -34, 46, 11)
  love.graphics.setLineWidth(2)
  love.graphics.setColor(0.72, 0.52, 0.26, alpha or 1)
  love.graphics.line(-38, 18, 38, 18)
  love.graphics.line(-35, 32, 35, 32)
  love.graphics.setLineWidth(1)
  love.graphics.pop()
end
local SEAT_COLORS = {
  { 0.90, 0.30, 0.25 }, { 0.25, 0.50, 0.95 },
  { 0.30, 0.78, 0.38 }, { 0.95, 0.72, 0.20 },
}
local function drawScoreboard()
  local x = 466
  love.graphics.setColor(0.12, 0.13, 0.18)
  love.graphics.rectangle("fill", x, 70, 154, 332, 10, 10)
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(1, 1, 1)
  love.graphics.printf("Ronda " .. round .. " · a " .. opts.target,
    x + 6, 78, 142, "center")
  local y = 100
  for _, seat in ipairs(activeSeats) do
    local p = players[seat]
    if seat == currentSeat and state == "game" then
      love.graphics.setColor(0.22, 0.34, 0.62)
      love.graphics.rectangle("fill", x + 5, y - 3, 144, 62, 7, 7)
    end
    love.graphics.setColor(SEAT_COLORS[seat])
    love.graphics.circle("fill", x + 17, y + 11, 8)
    love.graphics.setFont(fonts.mid)
    love.graphics.setColor(1, 1, 1)
    local name = playerName(seat) .. (isOwnSeat(seat) and " (tú)" or "")
    love.graphics.print(name, x + 30, y)
    love.graphics.setFont(fonts.big)
    love.graphics.printf(tostring(p.score), x + 104, y - 2, 42, "right")
    love.graphics.setFont(fonts.tiny)
    love.graphics.setColor(0.78, 0.80, 0.86)
    local detail
    if p.resigned then detail = "retirado"
    elseif p.finalEval then detail = p.finalEval.detail
    elseif seat == currentSeat and state == "game" then
      detail = rollsUsed == 0 and "por tirar"
        or ("tirada " .. rollsUsed .. " de 3")
    else detail = "esperando" end
    love.graphics.printf(detail, x + 10, y + 27, 136, "left")
    if p.finalDice then
      for i = 1, 5 do
        drawDie(x + 10 + (i - 1) * 27, y + 40, 21, p.finalDice[i])
      end
    end
    y = y + 64
  end
  love.graphics.setFont(fonts.tiny)
  love.graphics.setColor(0.65, 0.68, 0.78)
  local help = (state == "roundover" or state == "matchover")
    and "A seguir / revancha\nB menú"
    or "Cruceta · A apartar\nX tirar · Y plantarse\nStart pausa"
  if mode == "local" and state == "game" then
    help = "Cruceta · A apartar\nX tirar · Y plantarse\nStart pausa · L1 pista"
  end
  love.graphics.printf(help, x + 6, 362, 142, "center")
end
local function drawTable()
  local th = theme()
  love.graphics.setColor(th.rim)
  love.graphics.rectangle("fill", 14, 64, 442, 344, 16, 16)
  love.graphics.setColor(th.felt)
  love.graphics.rectangle("fill", 24, 74, 422, 324, 12, 12)
  love.graphics.setColor(th.dark)
  love.graphics.setLineWidth(2)
  love.graphics.rectangle("line", 36, 86, 398, 300, 10, 10)
  love.graphics.setLineWidth(1)
  -- Banner del turno
  love.graphics.setFont(fonts.big)
  love.graphics.setColor(1, 1, 1)
  local banner = ""
  if state == "roundover" then banner = "Fin de la ronda " .. round
  elseif state == "matchover" then banner = "Fin de la partida"
  elseif currentPlayer() then
    banner = isLocalHumanTurn() and mode == "lan" and "Tu turno"
      or ("Turno de " .. playerName(currentSeat))
  end
  love.graphics.printf(banner, 30, 88, 410, "center")
  -- Cubilete: en reposo a la izquierda; agitado sobre los dados al tirar.
  local time = love.timer.getTime()
  if phase == "anim" and anim then
    local t = anim.t / anim.dur
    local shake = math.sin(anim.t * 42) * 7 * (1 - t)
    local lift = t > 0.72 and (t - 0.72) / 0.28 * 46 or 0
    drawCup(235 + shake, 150 - lift, 0.92,
      math.sin(anim.t * 36) * 0.16 * (1 - t) - lift * 0.004,
      t > 0.9 and 1 - (t - 0.9) * 6 or 1)
  else
    drawCup(72, 150 + math.sin(time * 1.6) * 1.5, 0.72, -0.06)
  end
  -- Dados
  local size, gap = 72, 10
  local x0 = 235 - (5 * size + 4 * gap) / 2
  local y0 = 218
  for i = 1, 5 do
    local x = x0 + (i - 1) * (size + gap)
    local y = y0
    local value = dice and dice[i] or nil
    local rot = 0
    if phase == "anim" and anim and not held[i] then
      local t = anim.t / anim.dur
      local bounce = math.abs(math.sin((anim.t * 3.2 + i * 0.7) * math.pi))
      y = y - bounce * 34 * (1 - t * 0.55)
      x = x + math.sin(anim.t * 17 + i * 2.1) * 7 * (1 - t)
      rot = math.sin(anim.t * 13 + i * 1.7) * 0.55 * (1 - t)
      if t < 0.78 then
        value = (math.floor(anim.t * 16) + i * 2) % 6 + 1
      end
    end
    if held[i] and dice then y = y - 18 end
    drawDie(x, y, size, value, { rot = rot })
    if held[i] and dice then
      love.graphics.setColor(0.35, 0.95, 0.45)
      love.graphics.setLineWidth(3)
      love.graphics.rectangle("line", x - 3, y - 3, size + 6, size + 6, 12, 12)
      love.graphics.setLineWidth(1)
      love.graphics.setFont(fonts.tiny)
      love.graphics.printf("APARTADO", x - 4, y + size + 5, size + 8, "center")
    end
    if hintHeld and hintHeld[i] and not held[i] then
      love.graphics.setColor(0.35, 0.95, 0.45, 0.75
        + 0.25 * math.sin(time * 7))
      love.graphics.setLineWidth(3)
      love.graphics.rectangle("line", x - 6, y - 6, size + 12, size + 12, 14, 14)
      love.graphics.setLineWidth(1)
    end
    if i == cursor and humanCanAct() and rollsUsed >= 1 then
      love.graphics.setColor(1, 1, 1)
      love.graphics.polygon("fill", x + size / 2 - 9, y - 16,
        x + size / 2 + 9, y - 16, x + size / 2, y - 5)
    end
  end
  -- Jugada actual y tiradas
  love.graphics.setFont(fonts.mid)
  love.graphics.setColor(1, 1, 1)
  local handText = "Agita el cubilete y tira los cinco dados"
  if dice and phase ~= "anim" then
    handText = engine.evaluate(dice).detail
  elseif phase == "anim" then
    handText = "Rodando…"
  end
  love.graphics.printf(handText, 30, 318, 410, "center")
  for i = 1, 3 do
    local cx = 235 + (i - 2) * 34
    if i <= rollsUsed then love.graphics.setColor(1, 0.85, 0.35)
    else love.graphics.setColor(1, 1, 1, 0.30) end
    love.graphics.circle("fill", cx, 352, 8)
    love.graphics.setColor(0, 0, 0, 0.45)
    love.graphics.circle("line", cx, 352, 8)
  end
  love.graphics.setFont(fonts.tiny)
  love.graphics.setColor(1, 1, 1, 0.85)
  love.graphics.printf("tiradas", 185, 364, 100, "center")
end
local function drawGame()
  love.graphics.setFont(fonts.title)
  love.graphics.setColor(1, 1, 1)
  love.graphics.print("Cubilete", 24, 14)
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.75, 0.78, 0.85)
  local modeLabel = mode == "lan"
    and ("LAN · " .. #activeSeats .. " jugadores")
    or (#activeSeats .. " jugadores · IA " .. engine.LEVELS[opts.level].label)
  love.graphics.print(modeLabel, 190, 28)
  love.graphics.print("Select+Start salir", 500, 28)
  drawTable()
  drawScoreboard()
  love.graphics.setFont(fonts.mid)
  love.graphics.setColor(1, 0.92, 0.65)
  love.graphics.printf(message, 24, 420, 592, "center")
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.82, 0.85, 0.92)
  local prompt = ""
  if state == "roundover" then
    prompt = mode == "lan"
      and "A listo para la siguiente ronda · B salir"
      or "A siguiente ronda · B menú"
  elseif state == "matchover" then
    prompt = mode == "lan" and "A revancha · B salir" or "A revancha · B menú"
  elseif humanCanAct() then
    prompt = rollsUsed == 0 and "A/X agitar y tirar"
      or "Cruceta dado · A apartar · X tirar · Y plantarse"
        .. (mode == "local" and " · L1 pista" or "")
  end
  love.graphics.printf(prompt, 24, 448, 592, "center")
  if state == "roundover" or state == "matchover" then
    love.graphics.setColor(0, 0, 0, 0.45)
    love.graphics.rectangle("fill", 0, 0, W, H)
    love.graphics.setColor(0.12, 0.13, 0.18, 0.96)
    love.graphics.rectangle("fill", 92, 84, 456, 312, 14, 14)
    love.graphics.setFont(fonts.big)
    love.graphics.setColor(1, 1, 1)
    love.graphics.printf(message, 108, 96, 424, "center")
    local y = 156
    for _, seat in ipairs(activeSeats) do
      local p = players[seat]
      love.graphics.setColor(SEAT_COLORS[seat])
      love.graphics.circle("fill", 126, y + 14, 8)
      love.graphics.setFont(fonts.mid)
      love.graphics.setColor(seat == roundWinner and { 1, 0.88, 0.4 }
        or { 1, 1, 1 })
      love.graphics.print(playerName(seat)
        .. (isOwnSeat(seat) and " (tú)" or ""), 142, y)
      love.graphics.printf(tostring(p.score), 486, y, 42, "right")
      if p.finalDice then
        for i = 1, 5 do
          drawDie(142 + (i - 1) * 34, y + 24, 30, p.finalDice[i])
        end
        love.graphics.setFont(fonts.small)
        love.graphics.setColor(0.85, 0.87, 0.92)
        love.graphics.print(p.finalEval.detail, 322, y + 30)
      else
        love.graphics.setFont(fonts.small)
        love.graphics.setColor(0.75, 0.78, 0.85)
        love.graphics.print(p.resigned and "retirado" or "sin jugada",
          142, y + 28)
      end
      if readySet[seat] then
        love.graphics.setFont(fonts.tiny)
        love.graphics.setColor(0.4, 0.95, 0.5)
        love.graphics.print("listo ✓", 486, y + 28)
      end
      y = y + 58
    end
  elseif state == "pause" then
    love.graphics.setColor(0, 0, 0, 0.62)
    love.graphics.rectangle("fill", 0, 0, W, H)
    love.graphics.setColor(1, 1, 1)
    love.graphics.setFont(fonts.title)
    love.graphics.printf("Pausa", 0, 140, W, "center")
    love.graphics.setFont(fonts.mid)
    local lines = mode == "lan"
      and "B seguir\nX retirarte de la partida\nA salir al menú"
      or "B seguir\nX reiniciar la partida\nA salir al menú (queda guardada)"
    love.graphics.printf(lines, 0, 205, W, "center")
  end
end
local function drawMenu()
  love.graphics.setFont(fonts.title)
  love.graphics.setColor(1, 1, 1)
  love.graphics.print("Cubilete", 36, 18)
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.75, 0.78, 0.85)
  love.graphics.print("Dados de póker · 2 a 4 jugadores · Select+Start salir",
    36, 58)
  love.graphics.setFont(fonts.mid)
  local y0, rowH = 86, 24
  for i, item in ipairs(menuItems) do
    local y = y0 + (i - 1) * rowH
    if i == menuSel then
      love.graphics.setColor(0.22, 0.34, 0.62)
      love.graphics.rectangle("fill", 28, y - 3, 356, 23, 6, 6)
      love.graphics.setColor(1, 1, 1)
    else
      love.graphics.setColor(0.82, 0.85, 0.92)
    end
    love.graphics.print(item.label, 40, y)
  end
  -- Vista previa: cubilete y una escalera mayor sobre el tapete.
  local th = theme()
  love.graphics.setColor(th.rim)
  love.graphics.rectangle("fill", 402, 86, 214, 218, 14, 14)
  love.graphics.setColor(th.felt)
  love.graphics.rectangle("fill", 410, 94, 198, 202, 10, 10)
  drawCup(509, 158, 0.95, -0.08)
  local demo = { 6, 5, 4, 3, 2 }
  for i = 1, 5 do
    drawDie(420 + (i - 1) * 38, 222, 34, demo[i],
      { rot = (i - 3) * 0.05 })
  end
  love.graphics.setFont(fonts.tiny)
  love.graphics.setColor(1, 1, 1, 0.9)
  love.graphics.printf("As · K · Q · J · roja · negra\n"
    .. "Tres tiradas apartando dados", 410, 264, 198, "center")
  love.graphics.setColor(0.65, 0.68, 0.78)
  love.graphics.printf("A elegir · L/R o cruceta cambiar\n"
    .. "Mezcla humanos e IA en los asientos", 402, 322, 214, "center")
  if message ~= "" then
    love.graphics.setFont(fonts.small)
    love.graphics.setColor(1, 0.9, 0.6)
    love.graphics.print(message, 36, 452)
  end
end
local function drawLan()
  love.graphics.setFont(fonts.title)
  love.graphics.setColor(1, 1, 1)
  love.graphics.print(state == "lanwait" and "LAN: mesa de cubilete"
    or state == "ipedit" and "LAN: IP del anfitrión" or "LAN: unirse",
    36, 30)
  love.graphics.setFont(fonts.mid)
  if state == "lanwait" then
    love.graphics.print(lanStatus, 36, 104)
    if lanRole == "host" then
      love.graphics.print("Humanos en la mesa: " .. lanHumanCount()
        .. " de 4", 36, 146)
      love.graphics.print("IA de relleno: " .. lanAiCount()
        .. "  (L/R para cambiar)", 36, 178)
      love.graphics.print("Rondas para ganar: " .. opts.target, 36, 210)
      if lanMyIp then
        love.graphics.setFont(fonts.small)
        love.graphics.setColor(0.75, 0.78, 0.85)
        love.graphics.print("Tu IP: " .. lanMyIp
          .. "\nLas demás consolas: LAN: unirse, misma Wi-Fi.\n"
          .. "Si no te encuentran, que metan tu IP a mano.", 36, 252)
      end
      love.graphics.setFont(fonts.mid)
      love.graphics.setColor(1, 1, 1)
      love.graphics.print("A empezar la partida · B cancelar", 36, 410)
    else
      love.graphics.print("Humanos: " .. lanLobby.players
        .. " · IA de relleno: " .. lanLobby.ai
        .. " · a " .. lanLobby.target .. " rondas", 36, 150)
      love.graphics.setFont(fonts.small)
      love.graphics.setColor(0.75, 0.78, 0.85)
      love.graphics.print("El anfitrión empieza cuando la mesa esté lista.",
        36, 190)
      love.graphics.setFont(fonts.mid)
      love.graphics.setColor(1, 1, 1)
      love.graphics.print("B cancelar", 36, 410)
    end
  elseif state == "ipedit" then
    love.graphics.setFont(fonts.title)
    for i = 1, 4 do
      local x = 120 + (i - 1) * 110
      if i == ipSel then
        love.graphics.setColor(0.22, 0.34, 0.62)
        love.graphics.rectangle("fill", x - 8, 168, 92, 54, 8, 8)
      end
      love.graphics.setColor(1, 1, 1)
      love.graphics.printf(tostring(ipOctets[i]), x, 178, 76, "center")
      if i < 4 then love.graphics.print(".", x + 82, 178) end
    end
    love.graphics.setFont(fonts.small)
    love.graphics.print("Cruceta izquierda/derecha bloque · arriba/abajo número\n"
      .. "A conectar · B atrás", 36, 280)
  else
    local rows = {}
    for _, d in ipairs(lanDiscovered) do
      rows[#rows + 1] = "Mesa en " .. d.ip .. " (" .. d.players
        .. " humanos, a " .. d.target .. " rondas)"
    end
    rows[#rows + 1] = "Conectar a " .. opts.joinIp
    rows[#rows + 1] = "Meter IP a mano…"
    for i, label in ipairs(rows) do
      local y = 110 + (i - 1) * 34
      if i == savedSel then
        love.graphics.setColor(0.22, 0.34, 0.62)
        love.graphics.rectangle("fill", 28, y - 4, 560, 30, 6, 6)
      end
      love.graphics.setColor(1, 1, 1)
      love.graphics.print(label, 40, y)
    end
    love.graphics.setFont(fonts.small)
    love.graphics.setColor(0.75, 0.78, 0.85)
    love.graphics.print("Buscando mesas en tu Wi-Fi…"
      .. (lanMyIp and ("  Tu IP: " .. lanMyIp) or "")
      .. "\nA conectar · B atrás", 36, 420)
  end
end
function love.draw()
  love.graphics.clear(0.07, 0.08, 0.12)
  if state == "menu" then drawMenu()
  elseif state == "lanwait" or state == "lanjoin" or state == "ipedit" then
    drawLan()
  else drawGame() end
end

-- Ganchos de prueba (harness con mando falso; no afectan al juego) ---------
function love.setDiceQueueForTest(list)
  diceQueue = {}
  for _, s in ipairs(list or {}) do
    for i = 1, #s do diceQueue[#diceQueue + 1] = tonumber(s:sub(i, i)) end
  end
end
function love.getStateForTest()
  local scores, finals = {}, {}
  for seat = 1, 4 do
    scores[seat] = players[seat] and players[seat].score or -1
    finals[seat] = players[seat] and players[seat].finalDice
      and engine.diceToString(players[seat].finalDice) or ""
  end
  return {
    state = state, phase = phase, mode = mode, level = opts.level,
    menu = menuItems[menuSel] and menuItems[menuSel].label or nil,
    menuCount = #menuItems, menuSel = menuSel,
    menuLabels = (function() local t = {} for i, m in ipairs(menuItems) do t[i] = m.label end return t end)(), seats = table.concat(opts.seats, ","),
    players = #activeSeats, round = round, starter = starterSeat,
    turn = currentSeat, rolls = rollsUsed, cursor = cursor,
    dice = dice and engine.diceToString(dice) or "",
    held = engine.heldToString(held),
    scores = scores, finals = finals,
    roundWinner = roundWinner, matchWinner = matchWinner,
    theme = opts.theme, diceStyle = opts.diceStyle, target = opts.target,
    lanAi = opts.lanAi, lanRole = lanRole, lanSeat = lanMySeat,
    lanPlayers = lanHumanCount(), message = message,
    lanStatus = lanStatus,
  }
end
