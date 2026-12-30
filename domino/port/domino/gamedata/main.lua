-- Dominó español por parejas para PortMaster (v1, Smok).
-- Juego propio en LÖVE en el estilo de las apps de mesa de HeyPuter:
-- español, 640x480, todo con mando, sin assets externos.
-- Cuatro jugadores en dos parejas (1+3 contra 2+4), 28 fichas
-- doble-seis, siete por jugador y sin robo: quien no puede poner,
-- pasa. Primera mano: sale el doble seis. Cierre tras cuatro pases.
-- En la misma consola se mezclan humanos e IA (con pantalla de
-- pase de consola para no enseñar la mano); LAN hasta 4 consolas
-- con IA de relleno y manos ocultas de verdad.
-- Controles (rótulos físicos H700, índices raw, una sola fuente):
--   Cruceta/stick elegir ficha  A poner / confirmar extremo / pasar
--   X cambiar extremo o saltar a ficha jugable
--   Y pasar (solo si no hay jugada)   L1 pista (solo local)
--   L/R en menús cambiar opción B/Start pausa  Select+Start salir
-- Sin JIT: en el taller, LÖVE 11.3/LuaJIT ARM caía con segfault en
-- plena partida en otro juego de mesa; interpretado sobra aquí.
if jit then jit.off() end
local engine = require("engine")
local lan = require("lan")

local W, H = 640, 480
local BTN = { A = 4, B = 5, Y = 6, X = 7, L1 = 8, R1 = 9, SELECT = 10, START = 11 }
local fonts, sounds
local state = "menu" -- menu|game|pause|passconsole|handover|matchover|lanwait|lanjoin|ipedit
local menuItems, menuSel = {}, 1
local TARGETS = { 50, 100, 200, 300 }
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
local TILE_STYLES = {
  { id = "clasicas", label = "Fichas clásicas",
    body = { 0.96, 0.94, 0.88 }, edge = { 0.55, 0.50, 0.42 },
    pip = { 0.10, 0.10, 0.13 } },
  { id = "marfil", label = "Fichas marfil",
    body = { 0.93, 0.85, 0.68 }, edge = { 0.58, 0.46, 0.28 },
    pip = { 0.35, 0.20, 0.10 } },
  { id = "negras", label = "Fichas negras",
    body = { 0.13, 0.13, 0.16 }, edge = { 0.45, 0.45, 0.52 },
    pip = { 0.96, 0.94, 0.88 } },
  { id = "azules", label = "Fichas azules",
    body = { 0.16, 0.32, 0.68 }, edge = { 0.08, 0.16, 0.40 },
    pip = { 0.97, 0.97, 0.95 } },
}
local SEAT_LABEL = { human = "Humano", ai = "IA" }
local opts = {
  seats = { "human", "ai", "ai", "ai" }, level = "medio", target = 100,
  lanAi = 3, joinIp = "192.168.1.100", theme = "verde",
  tileStyle = "clasicas", sound = true,
}
local mode = "local" -- local|lan
local players = {}
local board = {}
local scores = { 0, 0 }
local handNo, openerSeat, currentSeat = 1, 1, 1
local forcedOpening = true
local passStreak = 0
local voids = { {}, {}, {}, {} }
local cursor, chosenEnd, hintMove, hintTimer = 1, nil, nil, 0
local message = ""
local phase = "turn" -- deal|turn|anim|between|waiting
local anim, aiTimer, betweenTimer, dealTimer = nil, nil, nil, nil
local pendingEnd = nil -- {kind=..., winnerSeat=...}
local handResult, matchWinnerTeam = nil, nil
local handFinished = false
local readySet = {}
local revealHands = nil
local lastAction = ""
local stats = { pairWins = { 0, 0 }, hands = 0, closures = 0, matches = 0 }
local deckQueue = {}
local hatPrev, repeatTimer = "c", 0
-- LAN
local lanRole, lanServer, lanConn, lanBuf = nil, nil, nil, ""
local lanClients, lanMySeat = {}, nil
local lanUdp, lanAnnounceTimer, lanDiscovered = nil, 0, {}
local lanMyIp, lanStatus = nil, ""
local lanLobby = { players = 1, ai = 3, target = 100 }
local ipOctets, ipSel, savedSel = { 192, 168, 1, 100 }, 1, 1

local function theme()
  for _, t in ipairs(THEMES) do if t.id == opts.theme then return t end end
  return THEMES[1]
end
local function tileStyle()
  for _, t in ipairs(TILE_STYLES) do
    if t.id == opts.tileStyle then return t end
  end
  return TILE_STYLES[1]
end
local function cycleIn(list, id, dir)
  local i = 1
  for j, t in ipairs(list) do if t.id == id then i = j end end
  return list[(i - 1 + dir) % #list + 1].id
end
local function playerName(seat)
  local p = players[seat]
  if p and p.type == "ai" then return "IA " .. seat end
  return "Jugador " .. seat
end
local function teamLabel(team) return team == 1 and "Pareja A" or "Pareja B" end
local function currentPlayer() return players[currentSeat] end
local function isOwnSeat(seat) return mode == "lan" and seat == lanMySeat end
local function humanSeats()
  local out = {}
  for seat = 1, 4 do
    if players[seat] and players[seat].type == "human" then
      out[#out + 1] = seat
    end
  end
  return out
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
local function viewSeat()
  if mode == "lan" then return lanMySeat end
  local humans = humanSeats()
  if #humans == 1 then return humans[1] end
  if currentPlayer() and currentPlayer().type == "human" then
    return currentSeat
  end
  return nil
end
local function forcedTile()
  if forcedOpening and #board == 0 then return { a = 6, b = 6 } end
  return nil
end
local function countsNow()
  local counts = {}
  for seat = 1, 4 do
    counts[seat] = players[seat] and players[seat].count or 0
  end
  return counts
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
    last = last * 0.45 + (math.random() * 2 - 1) * 0.55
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
  for i = 1, 4 do seats[i] = opts.seats[i] == "human" and "H" or "A" end
  pcall(function() love.filesystem.write("ajustes.txt", table.concat({
    "seats=" .. table.concat(seats), "level=" .. opts.level,
    "target=" .. opts.target, "lan_ai=" .. opts.lanAi,
    "join_ip=" .. opts.joinIp, "theme=" .. opts.theme,
    "tile_style=" .. opts.tileStyle,
    "sound=" .. (opts.sound and "1" or "0") }, "\n") .. "\n") end)
end
local function saveStats()
  pcall(function() love.filesystem.write("marcador.txt", string.format(
    "%d %d %d %d %d\n", stats.pairWins[1], stats.pairWins[2],
    stats.hands, stats.closures, stats.matches)) end)
end
local function loadSettings()
  local content = love.filesystem.read("ajustes.txt")
  if content then
    local kv = {}
    for k, v in content:gmatch("([%w_]+)=([^\n\r]+)") do kv[k] = v end
    if kv.seats and #kv.seats == 4 then
      for i = 1, 4 do
        opts.seats[i] = kv.seats:sub(i, i) == "H" and "human" or "ai"
      end
    end
    if engine.LEVELS[kv.level] then opts.level = kv.level end
    for _, t in ipairs(TARGETS) do
      if tonumber(kv.target) == t then opts.target = t end
    end
    local la = tonumber(kv.lan_ai)
    if la and la >= 0 and la <= 3 then opts.lanAi = la end
    if kv.join_ip and kv.join_ip:match("^%d+%.%d+%.%d+%.%d+$") then
      opts.joinIp = kv.join_ip
    end
    for _, t in ipairs(THEMES) do
      if t.id == kv.theme then opts.theme = t.id end
    end
    for _, t in ipairs(TILE_STYLES) do
      if t.id == kv.tile_style then opts.tileStyle = t.id end
    end
    if kv.sound == "0" then opts.sound = false end
  end
  local sc = love.filesystem.read("marcador.txt")
  if sc then
    local a, b, c, d, e = sc:match("(%d+) (%d+) (%d+) (%d+) (%d+)")
    if a then
      stats = { pairWins = { tonumber(a), tonumber(b) },
        hands = tonumber(c), closures = tonumber(d),
        matches = tonumber(e) }
    end
  end
end

local function saveMatch()
  if mode ~= "local" or state == "matchover" then return end
  if not players[1] then return end
  local lines = { "v1", "level=" .. opts.level, "target=" .. opts.target,
    "scores=" .. scores[1] .. "," .. scores[2],
    "hand=" .. handNo, "opener=" .. openerSeat,
    "forced=" .. (forcedOpening and "1" or "0"),
    "turn=" .. currentSeat, "passes=" .. passStreak,
    "board=" .. engine.boardToString(board) }
  for seat = 1, 4 do
    local p = players[seat]
    local voidStr = ""
    for v = 0, 6 do
      if voids[seat][v] then voidStr = voidStr .. v end
    end
    lines[#lines + 1] = string.format("p%d=%s,%s,%s", seat, p.type,
      engine.handToString(p.hand), voidStr == "" and "-" or voidStr)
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
  if not kv.hand or not kv.board then return nil end
  local boardLoaded = engine.boardFromString(kv.board)
  if not boardLoaded then return nil end
  local seats = {}
  for seat = 1, 4 do
    local raw = kv["p" .. seat]
    if not raw then return nil end
    local typ, handStr, voidStr =
      raw:match("^(%a+),([0-6%-]+),([0-6%-]+)$")
    if typ ~= "human" and typ ~= "ai" then return nil end
    local hand = engine.handFromString(handStr)
    if not hand then return nil end
    local void = {}
    if voidStr ~= "-" then
      for i = 1, #voidStr do void[tonumber(voidStr:sub(i, i))] = true end
    end
    seats[seat] = { type = typ, hand = hand, void = void }
  end
  return { kv = kv, seats = seats, board = boardLoaded }
end

-- Flujo de partida ---------------------------------------------------------
local lanBroadcast, lanSendTo, lanRelay
local beginTurn, finishHand

local function selectFirstPlayable()
  cursor, chosenEnd, hintMove = 1, nil, nil
  local p = currentPlayer()
  if p and p.hand then
    local moves = engine.legalMoves(p.hand, board, forcedTile())
    if #moves > 0 then cursor = moves[1].index end
    cursor = math.max(1, math.min(cursor, math.max(1, #p.hand)))
  end
end

local function needsHandover()
  if mode ~= "local" then return false end
  if #humanSeats() < 2 then return false end
  local p = currentPlayer()
  return p and p.type == "human"
end

function beginTurn()
  selectFirstPlayable()
  phase, anim, betweenTimer = "turn", nil, nil
  local p = currentPlayer()
  if needsHandover() then
    state = "passconsole"
    message = "Pasa la consola a " .. playerName(currentSeat)
    saveMatch()
    return
  end
  state = "game"
  if isAiTurn() then
    aiTimer = 0.75
    message = "Piensa " .. playerName(currentSeat) .. "…"
  elseif isLocalHumanTurn() then
    local moves = engine.legalMoves(p.hand, board, forcedTile())
    if forcedTile() then
      message = "Sales con el doble seis: A para ponerlo"
    elseif #board == 0 then
      message = "Abres la mano: elige ficha y pulsa A"
    elseif #moves == 0 then
      message = "No tienes jugada: Y para pasar"
    else
      message = mode == "local"
        and ("Turno de " .. playerName(currentSeat))
        or "Tu turno"
    end
  else
    message = "Turno de " .. playerName(currentSeat) .. "…"
  end
  saveMatch()
end

local function setupHand()
  board = {}
  passStreak = 0
  voids = { {}, {}, {}, {} }
  handResult, pendingEnd, revealHands = nil, nil, nil
  handFinished = false
  readySet = {}
  currentSeat = openerSeat
  phase, dealTimer, anim, aiTimer, betweenTimer = "deal", 0.85, nil, nil, nil
  state = "game"
  lastAction = ""
  message = "Mano " .. handNo .. ": reparte y sale "
    .. playerName(openerSeat)
    .. (forcedOpening and " con el doble seis" or "")
  play("shuffle")
  saveMatch()
end

local function dealLocalHands()
  local deckOrder = nil
  if #deckQueue > 0 then deckOrder = table.remove(deckQueue, 1) end
  local hands = engine.deal(nil, deckOrder)
  for seat = 1, 4 do
    players[seat].hand = hands[seat]
    players[seat].count = 7
  end
  return hands
end

local function findDoubleSix()
  for seat = 1, 4 do
    if players[seat].hand
      and engine.findTile(players[seat].hand, { a = 6, b = 6 }) then
      return seat
    end
  end
  return 1
end

local function startMatch(types)
  players = {}
  for seat = 1, 4 do
    players[seat] = { type = types[seat], hand = nil, count = 7 }
  end
  scores = { 0, 0 }
  handNo, matchWinnerTeam = 1, nil
  forcedOpening = true
  if mode == "local" or lanRole == "host" then
    dealLocalHands()
    openerSeat = findDoubleSix()
    setupHand()
  else
    -- Invitado: espera el HAND del anfitrión con su mano.
    openerSeat, currentSeat = 1, 1
    board, passStreak = {}, 0
    voids = { {}, {}, {}, {} }
    handResult, pendingEnd, revealHands = nil, nil, nil
    handFinished = false
    phase = "waiting"
    state = "game"
    message = "Esperando el reparto del anfitrión…"
  end
end

local function nextHandOrRematch()
  if matchWinnerTeam then
    scores = { 0, 0 }
    handNo, matchWinnerTeam = 1, nil
    forcedOpening = true
    if mode == "local" or lanRole == "host" then
      dealLocalHands()
      openerSeat = findDoubleSix()
      setupHand()
      return true
    end
    return false
  end
  handNo = handNo + 1
  forcedOpening = false
  openerSeat = engine.nextSeat(openerSeat)
  if mode == "local" or lanRole == "host" then
    dealLocalHands()
    setupHand()
    return true
  end
  return false
end

local function allHandsKnown()
  for seat = 1, 4 do
    if not players[seat].hand then return false end
  end
  return true
end

function finishHand(kind, winnerSeat)
  if handFinished then return end
  if not allHandsKnown() then
    pendingEnd = { kind = kind, winnerSeat = winnerSeat }
    phase = "waiting"
    message = "Fin de la mano: esperando la revelación…"
    return
  end
  handFinished = true
  local hands = {}
  for seat = 1, 4 do hands[seat] = players[seat].hand end
  handResult = engine.scoreHand(hands, kind, winnerSeat)
  handResult.kind = kind
  handResult.winnerSeat = winnerSeat
  stats.hands = stats.hands + 1
  if kind == "cierre" then stats.closures = stats.closures + 1 end
  if handResult.winnerTeam then
    scores[handResult.winnerTeam] =
      scores[handResult.winnerTeam] + handResult.points
  end
  readySet = {}
  local head
  if kind == "domino" then
    head = "¡Dominó de " .. playerName(winnerSeat) .. "!"
  else
    head = "¡Cierre! Nadie puede poner."
  end
  if handResult.winnerTeam then
    message = head .. " " .. teamLabel(handResult.winnerTeam)
      .. " suma " .. handResult.points .. " puntos ("
      .. scores[1] .. "–" .. scores[2] .. ")"
  else
    message = head .. " Empate a " .. handResult.totals[1]
      .. ": nadie suma (" .. scores[1] .. "–" .. scores[2] .. ")"
  end
  if handResult.winnerTeam
    and scores[handResult.winnerTeam] >= opts.target then
    matchWinnerTeam = handResult.winnerTeam
    stats.pairWins[matchWinnerTeam] = stats.pairWins[matchWinnerTeam] + 1
    stats.matches = stats.matches + 1
    state = "matchover"
    message = "¡Partida para la " .. teamLabel(matchWinnerTeam)
      .. "! " .. scores[1] .. "–" .. scores[2]
      .. " · " .. message
    if mode == "local" then love.filesystem.remove("partida.txt") end
    play("win")
  else
    state = "handover"
    play("round")
    saveMatch()
  end
  saveStats()
end

local function checkReady()
  if state ~= "handover" and state ~= "matchover" then return end
  if mode == "local" then return end
  for seat = 1, 4 do
    if players[seat].type == "human" and not readySet[seat] then
      return
    end
  end
  if lanRole == "host" then
    -- Reparte la siguiente mano y manda a cada invitado la suya.
    local rematch = matchWinnerTeam ~= nil
    if rematch then
      scores = { 0, 0 }
      handNo, matchWinnerTeam = 1, nil
      forcedOpening = true
      dealLocalHands()
      openerSeat = findDoubleSix()
    else
      handNo = handNo + 1
      forcedOpening = false
      openerSeat = engine.nextSeat(openerSeat)
      dealLocalHands()
    end
    for _, c in ipairs(lanClients) do
      lanSendTo(c, lan.encodeHand(handNo, openerSeat, forcedOpening,
        scores[1], scores[2],
        engine.handToString(players[c.seat].hand)))
    end
    setupHand()
  end
end

local function pressNext()
  if mode == "local" then
    nextHandOrRematch()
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

-- Jugadas ------------------------------------------------------------------
local function seatOrigin(seat)
  -- Desde dónde vuela la ficha de cada asiento.
  if seat == 1 then return 235, 405
  elseif seat == 2 then return 430, 210
  elseif seat == 3 then return 235, 92
  else return 42, 210 end
end

local function applyMove(seat, tile, side, source)
  if state ~= "game" or seat ~= currentSeat or phase == "anim"
    or phase == "between" or phase == "deal" then
    return false
  end
  local p = players[seat]
  local forced = forcedTile()
  if forced and not engine.sameTile(tile, forced) then return false end
  if p.hand and not engine.findTile(p.hand, tile) then return false end
  local boardBefore = engine.boardCopy(board)
  local oriented = engine.place(board, tile, side)
  if not oriented then
    board = boardBefore
    return false
  end
  if p.hand then engine.removeTile(p.hand, tile) end
  p.count = math.max(0, p.count - 1)
  passStreak = 0
  hintMove, chosenEnd = nil, nil
  local index = side == "L" and 1 or #board
  local fromX, fromY = seatOrigin(seat)
  anim = { tile = oriented, seat = seat, index = index, t = 0,
    dur = 0.45, fromX = fromX, fromY = fromY, pass = false }
  phase = "anim"
  lastAction = playerName(seat) .. " pone el "
    .. tile.a .. "-" .. tile.b
    .. (side == "L" and " a la izquierda"
      or side == "R" and " a la derecha" or " de salida")
  message = lastAction
  play(engine.isDouble(tile) and "double" or "clack",
    0.9 + math.random() * 0.25)
  if mode == "lan" and source ~= "remote" then
    lanBroadcast(lan.encodeMove(handNo, seat,
      engine.tileString(tile), side))
  end
  saveMatch()
  return true
end

local function applyPass(seat, source)
  if state ~= "game" or seat ~= currentSeat or phase == "anim"
    or phase == "between" or phase == "deal" then
    return false
  end
  local p = players[seat]
  if p.hand and engine.canPlay(p.hand, board, forcedTile()) then
    return false
  end
  local left, right = engine.ends(board)
  if left then voids[seat][left] = true end
  if right then voids[seat][right] = true end
  passStreak = passStreak + 1
  hintMove, chosenEnd = nil, nil
  anim = { seat = seat, t = 0, dur = 0.55, pass = true }
  phase = "anim"
  lastAction = playerName(seat) .. " pasa"
    .. (passStreak > 1 and (" (" .. passStreak .. " pases seguidos)")
      or "")
  message = lastAction
  play("pass")
  if mode == "lan" and source ~= "remote" then
    lanBroadcast(lan.encodePass(handNo, seat))
  end
  saveMatch()
  return true
end

local function afterAction()
  anim = nil
  if players[currentSeat].count == 0 then
    if mode == "lan" and lanRole == "host" then
      local hands = {}
      for seat = 1, 4 do
        hands[seat] = engine.handToString(players[seat].hand)
      end
      lanBroadcast(lan.encodeReveal(handNo, hands))
    end
    finishHand("domino", currentSeat)
    return
  end
  if passStreak >= 4 then
    if mode == "lan" and lanRole == "host" then
      local hands = {}
      for seat = 1, 4 do
        hands[seat] = engine.handToString(players[seat].hand)
      end
      lanBroadcast(lan.encodeReveal(handNo, hands))
    end
    finishHand("cierre", nil)
    return
  end
  currentSeat = engine.nextSeat(currentSeat)
  beginTurn()
end

local function aiAct()
  if not isAiTurn() or state ~= "game" or phase ~= "turn" then return end
  local p = currentPlayer()
  local move = engine.chooseMove({
    seat = currentSeat, hand = p.hand, board = board,
    counts = countsNow(), voids = voids, forced = forcedTile(),
    level = opts.level,
  })
  if move then
    applyMove(currentSeat, move.tile, move.side, "ai")
  else
    applyPass(currentSeat, "ai")
  end
end

local function hintForHuman()
  local p = currentPlayer()
  if not p or not p.hand then return end
  local move = engine.chooseMove({
    seat = currentSeat, hand = p.hand, board = board,
    counts = countsNow(), voids = voids, forced = forcedTile(),
    level = "dificil",
  })
  if move then
    hintMove, hintTimer = move, 3.5
    cursor = move.index
    chosenEnd = nil
    message = "Pista: yo pondría el " .. move.tile.a .. "-"
      .. move.tile.b
      .. (move.side == "L" and " a la izquierda"
        or move.side == "R" and " a la derecha" or " de salida")
  else
    message = "Pista: no hay jugada, toca pasar con Y"
  end
  play("click")
end

-- Menú ---------------------------------------------------------------------
local function buildMenu()
  menuItems = {}
  if loadSave() then
    menuItems[#menuItems + 1] =
      { label = "Continuar partida", action = "continue" }
  end
  menuItems[#menuItems + 1] =
    { label = "Jugar en esta consola", action = "play" }
  menuItems[#menuItems + 1] =
    { label = "LAN: crear mesa (4)", action = "lancreate" }
  menuItems[#menuItems + 1] =
    { label = "LAN: unirse a una mesa", action = "lanjoin" }
  local pairOf = { "A", "B", "A", "B" }
  for seat = 1, 4 do
    menuItems[#menuItems + 1] = {
      label = "Asiento " .. seat .. " (pareja " .. pairOf[seat]
        .. "): " .. SEAT_LABEL[opts.seats[seat]],
      action = "seat" .. seat }
  end
  menuItems[#menuItems + 1] = { label = "Nivel IA: "
    .. engine.LEVELS[opts.level].label, action = "level" }
  menuItems[#menuItems + 1] =
    { label = "Partida a puntos: " .. opts.target, action = "target" }
  menuItems[#menuItems + 1] =
    { label = "IA de relleno en LAN: " .. opts.lanAi, action = "lanai" }
  menuItems[#menuItems + 1] =
    { label = "Tapete: " .. theme().label, action = "theme" }
  menuItems[#menuItems + 1] =
    { label = "Fichas: " .. tileStyle().label, action = "tilestyle" }
  menuItems[#menuItems + 1] =
    { label = "Sonido: " .. (opts.sound and "sí" or "no"),
      action = "sound" }
  menuItems[#menuItems + 1] = { label = "Marcador histórico: A "
    .. stats.pairWins[1] .. " · B " .. stats.pairWins[2]
    .. " (" .. stats.hands .. " manos)", action = "stats" }
  menuItems[#menuItems + 1] = { label = "Salir", action = "quit" }
  menuSel = math.max(1, math.min(menuSel, #menuItems))
end

local function cycleLevel(dir)
  local i = 1
  for j, l in ipairs(engine.LEVEL_ORDER) do
    if l == opts.level then i = j end
  end
  opts.level = engine.LEVEL_ORDER[(i - 1 + dir) % #engine.LEVEL_ORDER + 1]
end

local lanCreate, lanJoinScreen
local function menuAdjust(dir)
  local item = menuItems[menuSel]
  if not item then return end
  local a = item.action
  if a:match("^seat") then
    local seat = tonumber(a:sub(5))
    opts.seats[seat] = opts.seats[seat] == "human" and "ai" or "human"
  elseif a == "level" then cycleLevel(dir)
  elseif a == "target" then
    local i = 1
    for j, t in ipairs(TARGETS) do if t == opts.target then i = j end end
    opts.target = TARGETS[(i - 1 + dir) % #TARGETS + 1]
  elseif a == "lanai" then opts.lanAi = (opts.lanAi + dir) % 4
  elseif a == "theme" then opts.theme = cycleIn(THEMES, opts.theme, dir)
  elseif a == "tilestyle" then
    opts.tileStyle = cycleIn(TILE_STYLES, opts.tileStyle, dir)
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
    local sa, sb = (kv.scores or "0,0"):match("(%d+),(%d+)")
    scores = { tonumber(sa) or 0, tonumber(sb) or 0 }
    handNo = tonumber(kv.hand) or 1
    openerSeat = tonumber(kv.opener) or 1
    forcedOpening = kv.forced == "1"
    currentSeat = tonumber(kv.turn) or openerSeat
    passStreak = tonumber(kv.passes) or 0
    board = fromSave.board
    players = {}
    voids = { {}, {}, {}, {} }
    for seat = 1, 4 do
      local data = fromSave.seats[seat]
      players[seat] = { type = data.type, hand = data.hand,
        count = #data.hand }
      voids[seat] = data.void
    end
    handResult, pendingEnd, revealHands = nil, nil, nil
    handFinished, matchWinnerTeam = false, nil
    readySet = {}
    message = "Partida recuperada: mano " .. handNo
      .. " · " .. scores[1] .. "–" .. scores[2]
    beginTurn()
    message = "Partida recuperada: mano " .. handNo
      .. " · " .. scores[1] .. "–" .. scores[2]
    return
  end
  local humans = 0
  for seat = 1, 4 do
    if opts.seats[seat] == "human" then humans = humans + 1 end
  end
  if humans < 1 then
    message = "Deja al menos un asiento humano"
    play("error"); return
  end
  local types = {}
  for seat = 1, 4 do types[seat] = opts.seats[seat] end
  startMatch(types)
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
    stats = { pairWins = { 0, 0 }, hands = 0, closures = 0, matches = 0 }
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
function lanSendTo(client, line)
  pcall(function() client.conn:send(line .. "\n") end)
end
function lanBroadcast(line)
  if mode ~= "lan" then return end
  if lanRole == "host" then
    for _, c in ipairs(lanClients) do lanSendTo(c, line) end
  elseif lanConn then
    pcall(function() lanConn:send(line .. "\n") end)
  end
end
function lanRelay(line, exceptSeat)
  if lanRole ~= "host" then return end
  for _, c in ipairs(lanClients) do
    if c.seat ~= exceptSeat then lanSendTo(c, line) end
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
  print("[domino] LAN host ip=" .. tostring(lanMyIp)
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
  print("[domino] LAN connect " .. ip .. " -> " .. tostring(conn)
    .. " " .. tostring(cerr))
  if not conn then
    lanStatus = "Sin respuesta en " .. ip; play("error"); return
  end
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
  if humans + ai ~= 4 then
    lanStatus = "La mesa es de 4: añade IA de relleno con L/R"
    play("error"); return
  end
  local types, seats = {}, {}
  for seat = 1, 4 do
    types[seat] = seat <= humans and "human" or "ai"
    seats[#seats + 1] = types[seat] == "human" and "H" or "A"
  end
  local seatsStr = table.concat(seats)
  for _, c in ipairs(lanClients) do
    lanSendTo(c, string.format("START you=%d target=%d seats=%s",
      c.seat, opts.target, seatsStr))
  end
  if lanUdp then pcall(function() lanUdp:close() end); lanUdp = nil end
  if lanServer then pcall(function() lanServer:close() end); lanServer = nil end
  startMatch(types)
  for _, c in ipairs(lanClients) do
    lanSendTo(c, lan.encodeHand(handNo, openerSeat, forcedOpening,
      scores[1], scores[2],
      engine.handToString(players[c.seat].hand)))
  end
  message = "Mesa LAN de 4. " .. message
end

local function convertSeat(seat, source)
  local p = players[seat]
  if not p or p.type == "ai" then return end
  p.type = "ai"
  readySet[seat] = true
  message = playerName(seat) .. " se va: la IA lleva su asiento"
  if mode == "lan" and source ~= "remote" and lanRole == "host" then
    lanRelay("CONVERT player=" .. seat, seat)
  end
  if state == "game" and seat == currentSeat and phase == "turn"
    and isAiTurn() then
    aiTimer = 0.6
  end
  if state == "handover" or state == "matchover" then checkReady() end
end

local function lanInvalid(fromSeat)
  if lanRole == "host" and fromSeat then
    message = "Jugada inválida del asiento " .. fromSeat
      .. ": la IA lleva su asiento"
    convertSeat(fromSeat, "local")
  else
    message = "Mensaje inválido del anfitrión; conexión cortada"
    lanClose()
    state, matchWinnerTeam = "matchover", nil
  end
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
    for seat = 1, 4 do
      types[seat] = msg.seats:sub(seat, seat) == "A" and "ai" or "human"
    end
    startMatch(types)
    message = "Mesa LAN: eres el asiento " .. msg.you
      .. " (pareja " .. (msg.you % 2 == 1 and "A" or "B")
      .. "). Esperando el reparto…"
  elseif msg.type == "hand" and lanRole == "guest" then
    local hand = engine.handFromString(msg.tiles)
    if not hand or #hand ~= 7 then lanInvalid(nil); return end
    handNo, openerSeat = msg.hand, msg.opener
    forcedOpening = msg.forced
    scores = { msg.scores[1], msg.scores[2] }
    if msg.hand == 1 and msg.scores[1] == 0 and msg.scores[2] == 0 then
      matchWinnerTeam = nil
    end
    for seat = 1, 4 do
      players[seat].count = 7
      players[seat].hand = seat == lanMySeat and hand or nil
    end
    engine.sortHand(players[lanMySeat].hand)
    setupHand()
  elseif msg.type == "move" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    local tile = engine.parseTile(msg.tile)
    if msg.hand ~= handNo or not tile
      or not applyMove(msg.player, tile, msg.side, "remote") then
      lanInvalid(fromSeat)
      return
    end
    if lanRole == "host" then
      lanRelay(lan.encodeMove(msg.hand, msg.player, msg.tile, msg.side),
        fromSeat)
    end
  elseif msg.type == "pass" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    if msg.hand ~= handNo
      or not applyPass(msg.player, "remote") then
      lanInvalid(fromSeat)
      return
    end
    if lanRole == "host" then
      lanRelay(lan.encodePass(msg.hand, msg.player), fromSeat)
    end
  elseif msg.type == "reveal" and lanRole == "guest" then
    if msg.hand ~= handNo then return end
    revealHands = {}
    for seat = 1, 4 do
      local hand = engine.handFromString(msg.hands[seat])
      if not hand then lanInvalid(nil); return end
      revealHands[seat] = hand
      players[seat].hand = hand
      players[seat].count = #hand
    end
    if pendingEnd then
      local pending = pendingEnd
      pendingEnd = nil
      phase = "turn"
      finishHand(pending.kind, pending.winnerSeat)
    end
  elseif msg.type == "next" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    readySet[msg.player] = true
    if lanRole == "host" then
      lanRelay("NEXT player=" .. msg.player, fromSeat)
    end
    message = playerName(msg.player) .. " quiere seguir"
    checkReady()
  elseif msg.type == "convert" then
    convertSeat(msg.player, "remote")
  elseif msg.type == "leave" and lanRole == "host" then
    convertSeat(msg.player, "local")
  end
end

local function lanPoll(dt)
  if lanRole == "host" and lanServer then
    lanAnnounceTimer = lanAnnounceTimer - dt
    if lanAnnounceTimer <= 0 and lanUdp and lanMyIp then
      lanAnnounceTimer = 1
      local packet = lan.encodeAnnounce(lanMyIp, lan.TCP_PORT,
        opts.target, lanHumanCount())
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
        lanClients[#lanClients + 1] =
          { conn = conn, buf = "", seat = seat }
        print("[domino] LAN guest seat=" .. seat)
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
          lanDiscovered[#lanDiscovered + 1] = { ip = ann.ip,
            port = ann.port, target = ann.target,
            players = ann.players, seen = love.timer.getTime() }
          play("click")
        end
      end
    end
    local now = love.timer.getTime()
    for i = #lanDiscovered, 1, -1 do
      if now - lanDiscovered[i].seen > 4 then
        table.remove(lanDiscovered, i)
      end
    end
  end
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
          or state == "handover" then
          message = "El anfitrión se ha desconectado"
          state, matchWinnerTeam = "matchover", nil
        elseif state == "lanwait" then
          lanStatus = "Conexión cerrada por el anfitrión"
        end
        lanConn = nil
        break
      elseif not data then break end
    end
  end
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
            if msg and msg.type ~= "hello" then
              lanHandle(msg, client.seat)
            end
          end
        end
        if err == "closed" then
          local seat = client.seat
          table.remove(lanClients, i)
          pcall(function() client.conn:close() end)
          if state == "lanwait" then
            for j, c in ipairs(lanClients) do c.seat = j + 1 end
            lanSendLobby()
          elseif state == "game" or state == "pause"
            or state == "handover" then
            convertSeat(seat, "local")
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

local function selectedMoves()
  local p = currentPlayer()
  if not p or not p.hand or not p.hand[cursor] then return {} end
  local tile = p.hand[cursor]
  local out = {}
  for _, move in ipairs(engine.legalMoves(p.hand, board, forcedTile())) do
    if move.index == cursor then out[#out + 1] = move end
  end
  return out
end

local function pressA()
  if state == "menu" then menuActivate()
  elseif state == "passconsole" then
    state = "game"
    play("click")
    local p = currentPlayer()
    local moves = engine.legalMoves(p.hand, board, forcedTile())
    if forcedTile() then
      message = "Sales con el doble seis: A para ponerlo"
    elseif #moves == 0 then
      message = "No tienes jugada: Y para pasar"
    else
      message = "Turno de " .. playerName(currentSeat)
    end
  elseif state == "pause" then
    if mode == "lan" then
      if lanRole == "guest" and lanMySeat then
        lanBroadcast("LEAVE player=" .. lanMySeat)
      end
      lanClose()
    end
    mode = "local"; state = "menu"; buildMenu()
  elseif state == "handover" or state == "matchover" then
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
    local p = currentPlayer()
    local allMoves = engine.legalMoves(p.hand, board, forcedTile())
    if #allMoves == 0 then
      applyPass(currentSeat, "local")
      return
    end
    local moves = selectedMoves()
    if #moves == 0 then
      play("error")
      message = "Esa ficha no encaja: X salta a una jugable"
      return
    end
    if #moves == 2 and not chosenEnd then
      chosenEnd = "L"
      play("click")
      message = "Encaja en los dos extremos: X cambia, A confirma"
      return
    end
    local move = moves[1]
    if chosenEnd then
      for _, m in ipairs(moves) do
        if m.side == chosenEnd then move = m end
      end
    end
    applyMove(currentSeat, move.tile, move.side, "local")
  end
end

local function pressB()
  if state == "pause" then state = "game"; play("click")
  elseif state == "handover" or state == "matchover" then
    if mode == "lan" then lanClose() end
    mode = "local"; state = "menu"; buildMenu()
  elseif state == "lanwait" or state == "lanjoin" then
    lanClose(); mode = "local"; state = "menu"; buildMenu()
  elseif state == "ipedit" then lanJoinScreen(true)
  elseif state == "game" then state = "pause"; play("click") end
end

local function pressX()
  if state == "pause" then
    if mode == "lan" then
      if lanRole == "guest" and lanMySeat then
        lanBroadcast("LEAVE player=" .. lanMySeat)
        lanClose()
        mode = "local"; state = "menu"; buildMenu()
      else
        message = "Eres el anfitrión: A sale y cierra la mesa"
        state = "game"
      end
    elseif mode == "local" then
      local types = {}
      for seat = 1, 4 do types[seat] = players[seat].type end
      startMatch(types)
    end
    return
  end
  if not humanCanAct() then return end
  local moves = selectedMoves()
  if #moves == 2 then
    chosenEnd = chosenEnd == "R" and "L" or "R"
    play("click")
    message = "Extremo elegido: "
      .. (chosenEnd == "L" and "izquierda" or "derecha")
      .. " · A confirma"
    return
  end
  -- Salta a la siguiente ficha jugable.
  local p = currentPlayer()
  local legal = engine.legalMoves(p.hand, board, forcedTile())
  if #legal == 0 then
    play("error"); message = "No hay jugada: Y para pasar"
    return
  end
  local seen = {}
  for _, m in ipairs(legal) do seen[m.index] = true end
  for step = 1, #p.hand do
    local idx = (cursor - 1 + step) % #p.hand + 1
    if seen[idx] then
      cursor, chosenEnd = idx, nil
      play("click", 1.3)
      return
    end
  end
end

local function pressY()
  if not humanCanAct() then return end
  local p = currentPlayer()
  if engine.canPlay(p.hand, board, forcedTile()) then
    play("error")
    message = "Tienes jugada: no puedes pasar"
  else
    applyPass(currentSeat, "local")
  end
end

local function pressL1()
  if state == "menu" then menuAdjust(-1); return end
  if state == "lanwait" and lanRole == "host" then
    opts.lanAi = (opts.lanAi + 3) % 4
    saveSettings(); lanSendLobby(); play("click"); return
  end
  if humanCanAct() and mode == "local" then hintForHuman() end
end

local function pressR1()
  if state == "menu" then menuAdjust(1); return end
  if state == "lanwait" and lanRole == "host" then
    opts.lanAi = (opts.lanAi + 1) % 4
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
  if state == "game" and df ~= 0 and humanCanAct() then
    local p = currentPlayer()
    if p.hand and #p.hand > 0 then
      cursor = (cursor - 1 + df) % #p.hand + 1
      chosenEnd = nil
      play("click", 1.4)
    end
  end
end

function love.load()
  fonts = {
    title = love.graphics.newFont(34), big = love.graphics.newFont(21),
    mid = love.graphics.newFont(16), small = love.graphics.newFont(13),
    tiny = love.graphics.newFont(11),
  }
  local ok, snd = pcall(function() return {
    click = makeTone(660, 0.05, 0.20), hold = makeTone(440, 0.07, 0.25),
    error = makeTone(160, 0.12, 0.25), pass = makeTone(330, 0.16, 0.25),
    round = makeTone(659, 0.22, 0.28), win = makeTone(784, 0.4, 0.3),
    shuffle = makeNoise(0.35, 0.45), clack = makeNoise(0.05, 0.7),
    double = makeNoise(0.09, 0.85) } end)
  sounds = ok and snd or {}
  math.randomseed(os.time() + math.floor(love.timer.getTime() * 1000) % 100000)
  loadSettings()
  buildMenu()
  print("[domino] v1 cargado joinIp=" .. opts.joinIp
    .. " saveDir=" .. love.filesystem.getSaveDirectory())
end

function love.joystickpressed(joystick, button)
  print(string.format("[domino] boton raw=%d estado=%s", button, state))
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
    if hintTimer <= 0 then hintMove = nil end
  end
  if state == "game" then
    if phase == "deal" and dealTimer then
      dealTimer = dealTimer - dt
      if dealTimer <= 0 then
        dealTimer = nil
        beginTurn()
      end
    elseif phase == "anim" and anim then
      anim.t = anim.t + dt
      if anim.t >= anim.dur then
        phase = "between"
        betweenTimer = 0.35
      end
    elseif phase == "between" and betweenTimer then
      betweenTimer = betweenTimer - dt
      if betweenTimer <= 0 then
        betweenTimer = nil
        afterAction()
      end
    elseif phase == "turn" and aiTimer then
      aiTimer = aiTimer - dt
      if aiTimer <= 0 then
        aiTimer = nil
        aiAct()
      end
    end
  end
  lanPoll(dt)
end

-- Dibujo -------------------------------------------------------------------
local PIP_POS = {
  [0] = {},
  [1] = { { 0, 0 } },
  [2] = { { -1, -1 }, { 1, 1 } },
  [3] = { { -1, -1 }, { 0, 0 }, { 1, 1 } },
  [4] = { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } },
  [5] = { { -1, -1 }, { 1, -1 }, { 0, 0 }, { -1, 1 }, { 1, 1 } },
  [6] = { { -1, -1 }, { 1, -1 }, { -1, 0 }, { 1, 0 },
    { -1, 1 }, { 1, 1 } },
}

local function drawPips(cx, cy, half, value, style)
  love.graphics.setColor(style.pip)
  local r = math.max(1.2, half * 0.16)
  local o = half * 0.52
  for _, pos in ipairs(PIP_POS[value]) do
    love.graphics.circle("fill", cx + pos[1] * o, cy + pos[2] * o, r)
  end
end

-- Ficha centrada en (cx,cy). vertical: mitades arriba/abajo.
-- optsDraw: faceDown, flip (intercambia mitades), alpha, scale,
-- highlight (color de borde), dim.
local function drawTile(cx, cy, w, h, tile, vertical, optsDraw)
  optsDraw = optsDraw or {}
  local st = tileStyle()
  local scale = optsDraw.scale or 1
  w, h = w * scale, h * scale
  local alpha = optsDraw.alpha or 1
  love.graphics.setColor(0, 0, 0, 0.30 * alpha)
  love.graphics.rectangle("fill", cx - w / 2 + 2, cy - h / 2 + 3, w, h,
    4, 4)
  if optsDraw.faceDown then
    love.graphics.setColor(0.16, 0.20, 0.42, alpha)
    love.graphics.rectangle("fill", cx - w / 2, cy - h / 2, w, h, 4, 4)
    love.graphics.setColor(0.85, 0.75, 0.45, alpha)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", cx - w / 2 + 3, cy - h / 2 + 3,
      w - 6, h - 6, 3, 3)
    love.graphics.setLineWidth(1)
    return
  end
  local body = st.body
  if optsDraw.dim then
    body = { body[1] * 0.72, body[2] * 0.72, body[3] * 0.72 }
  end
  love.graphics.setColor(body[1], body[2], body[3], alpha)
  love.graphics.rectangle("fill", cx - w / 2, cy - h / 2, w, h, 4, 4)
  love.graphics.setColor(st.edge[1], st.edge[2], st.edge[3], alpha)
  love.graphics.setLineWidth(math.max(1, w * 0.045))
  love.graphics.rectangle("line", cx - w / 2, cy - h / 2, w, h, 4, 4)
  love.graphics.setLineWidth(1)
  local first, second = tile.a, tile.b
  if optsDraw.flip then first, second = second, first end
  if vertical then
    love.graphics.setColor(st.edge[1], st.edge[2], st.edge[3], alpha)
    love.graphics.line(cx - w / 2 + 3, cy, cx + w / 2 - 3, cy)
    drawPips(cx, cy - h / 4, math.min(w, h / 2) / 2, first, st)
    drawPips(cx, cy + h / 4, math.min(w, h / 2) / 2, second, st)
    love.graphics.setColor(st.pip[1], st.pip[2], st.pip[3], alpha)
    love.graphics.circle("fill", cx, cy, math.max(1.2, w * 0.055))
  else
    love.graphics.setColor(st.edge[1], st.edge[2], st.edge[3], alpha)
    love.graphics.line(cx, cy - h / 2 + 3, cx, cy + h / 2 - 3)
    drawPips(cx - w / 4, cy, math.min(w / 2, h) / 2, first, st)
    drawPips(cx + w / 4, cy, math.min(w / 2, h) / 2, second, st)
    love.graphics.setColor(st.pip[1], st.pip[2], st.pip[3], alpha)
    love.graphics.circle("fill", cx, cy, math.max(1.2, h * 0.07))
  end
  if optsDraw.highlight then
    local c = optsDraw.highlight
    love.graphics.setColor(c[1], c[2], c[3], alpha)
    love.graphics.setLineWidth(3)
    love.graphics.rectangle("line", cx - w / 2 - 2, cy - h / 2 - 2,
      w + 4, h + 4, 6, 6)
    love.graphics.setLineWidth(1)
  end
end

-- Posiciones de la cadena en serpiente: 10 fichas por fila.
local function boardSlots()
  local slots = {}
  local cols, tileW, tileH, gap = 10, 36, 18, 2
  local x0 = 235 - (cols * tileW + (cols - 1) * gap) / 2 + tileW / 2
  local rowsY = { 138, 188, 238, 288 }
  for i = 1, #board do
    local row = math.floor((i - 1) / cols)
    local col = (i - 1) % cols
    local flip = row % 2 == 1
    if flip then col = cols - 1 - col end
    slots[i] = {
      x = x0 + col * (tileW + gap), y = rowsY[row + 1] or 288,
      w = tileW, h = tileH, flip = flip, row = row,
    }
  end
  return slots
end

local SEAT_COLORS = {
  { 0.90, 0.30, 0.25 }, { 0.25, 0.50, 0.95 },
  { 0.30, 0.78, 0.38 }, { 0.95, 0.72, 0.20 },
}

local function drawScoreboard()
  local x = 466
  love.graphics.setColor(0.12, 0.13, 0.18)
  love.graphics.rectangle("fill", x, 64, 154, 344, 10, 10)
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(1, 1, 1)
  love.graphics.printf("Mano " .. handNo .. " · a " .. opts.target,
    x + 6, 72, 142, "center")
  local y = 94
  for team = 1, 2 do
    love.graphics.setColor(0.18, 0.20, 0.28)
    love.graphics.rectangle("fill", x + 6, y, 142, 44, 7, 7)
    love.graphics.setFont(fonts.mid)
    love.graphics.setColor(1, 1, 1)
    love.graphics.print(teamLabel(team), x + 14, y + 4)
    love.graphics.setFont(fonts.title)
    love.graphics.printf(tostring(scores[team]), x + 88, y + 2, 52,
      "right")
    love.graphics.setFont(fonts.tiny)
    love.graphics.setColor(0.78, 0.80, 0.86)
    local seats = team == 1 and "asientos 1+3" or "asientos 2+4"
    love.graphics.print(seats, x + 14, y + 27)
    y = y + 50
  end
  y = y + 4
  for seat = 1, 4 do
    local p = players[seat]
    if p then
      if seat == currentSeat and state == "game" then
        love.graphics.setColor(0.22, 0.34, 0.62)
        love.graphics.rectangle("fill", x + 5, y - 3, 144, 34, 7, 7)
      end
      love.graphics.setColor(SEAT_COLORS[seat])
      love.graphics.circle("fill", x + 17, y + 10, 8)
      love.graphics.setFont(fonts.small)
      love.graphics.setColor(1, 1, 1)
      local name = playerName(seat) .. (isOwnSeat(seat) and " (tú)" or "")
      love.graphics.print(name, x + 30, y)
      love.graphics.setFont(fonts.tiny)
      love.graphics.setColor(0.78, 0.80, 0.86)
      local detail = p.count .. (p.count == 1 and " ficha" or " fichas")
      if seat == openerSeat then detail = detail .. " · salió" end
      if voids[seat] and next(voids[seat]) then
        local failed = {}
        for v = 0, 6 do
          if voids[seat][v] then failed[#failed + 1] = v end
        end
        detail = detail .. " · falla " .. table.concat(failed, "/")
      end
      love.graphics.printf(detail, x + 30, y + 16, 118, "left")
      y = y + 38
    end
  end
  love.graphics.setFont(fonts.tiny)
  love.graphics.setColor(0.65, 0.68, 0.78)
  local help = (state == "handover" or state == "matchover")
    and "A seguir / revancha\nB menú"
    or "Cruceta ficha · A poner\nX extremo · Y pasar\nStart pausa"
  if mode == "local" and state == "game" then
    help = "Cruceta ficha · A poner\nX extremo · Y pasar\nL1 pista · Start pausa"
  end
  love.graphics.printf(help, x + 6, 362, 142, "center")
end

local function drawSeatBacks()
  -- Fichas boca abajo y cuenta de los otros asientos.
  local positions = {
    [2] = { x = 438, y = 210, vertical = true },
    [3] = { x = 235, y = 92, vertical = false },
    [4] = { x = 32, y = 210, vertical = true },
  }
  local view = viewSeat()
  for seat = 2, 4 do
    local p = players[seat]
    if p and seat ~= view then
      local pos = positions[seat]
      local n = math.min(p.count, 7)
      for i = 1, n do
        local off = (i - (n + 1) / 2) * 13
        if pos.vertical then
          drawTile(pos.x, pos.y + off, 20, 12, nil, false,
            { faceDown = true })
        else
          drawTile(pos.x + off, pos.y, 12, 20, nil, true,
            { faceDown = true })
        end
      end
      love.graphics.setFont(fonts.tiny)
      love.graphics.setColor(1, 1, 1, 0.9)
      local label = playerName(seat) .. " · " .. p.count
      if pos.vertical then
        love.graphics.printf(label, pos.x - 34, pos.y + 58, 68, "center")
      else
        love.graphics.printf(label, pos.x - 60, pos.y + 14, 120, "center")
      end
      if seat == currentSeat and state == "game" then
        love.graphics.setColor(1, 0.88, 0.4)
        love.graphics.circle("fill", pos.x, pos.y - 34, 5)
      end
    end
  end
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
  drawSeatBacks()
  -- Cadena
  local slots = boardSlots()
  local left, right = engine.ends(board)
  for i, tile in ipairs(board) do
    if not (anim and not anim.pass and anim.index == i
      and phase == "anim") then
      local slot = slots[i]
      local isDouble = engine.isDouble(tile)
      local highlight = nil
      if i == 1 or i == #board then
        highlight = { 1, 0.88, 0.4 }
        if chosenEnd == "L" and i == 1 then
          highlight = { 0.4, 0.95, 0.5 }
        elseif chosenEnd == "R" and i == #board then
          highlight = { 0.4, 0.95, 0.5 }
        end
      end
      if isDouble then
        drawTile(slot.x, slot.y, 18, 36, tile, true,
          { highlight = highlight })
      else
        drawTile(slot.x, slot.y, slot.w, slot.h, tile, false,
          { flip = slot.flip, highlight = highlight })
      end
    end
  end
  if #board > 0 then
    love.graphics.setFont(fonts.tiny)
    love.graphics.setColor(1, 0.92, 0.65)
    local first, last = slots[1], slots[#board]
    love.graphics.printf("< " .. left, first.x - 30, first.y - 30, 60,
      "center")
    love.graphics.printf(right .. " >", last.x - 30, last.y + 20, 60,
      "center")
  else
    love.graphics.setFont(fonts.big)
    love.graphics.setColor(1, 1, 1, 0.85)
    love.graphics.printf(phase == "deal" and "Repartiendo…"
      or "La mesa espera la salida", 60, 196, 350, "center")
  end
  -- Animación de la ficha que entra / pase
  if anim and phase == "anim" then
    local t = math.min(1, anim.t / anim.dur)
    local ease = 1 - (1 - t) * (1 - t)
    if anim.pass then
      local x, y = seatOrigin(anim.seat)
      love.graphics.setFont(fonts.big)
      love.graphics.setColor(1, 0.92, 0.65, 1 - t * 0.4)
      love.graphics.printf("¡PASA!", x - 60, y - 52 - t * 18, 120,
        "center")
    else
      local slot = slots[anim.index]
      if slot then
        local x = anim.fromX + (slot.x - anim.fromX) * ease
        local y = anim.fromY + (slot.y - anim.fromY) * ease
          - math.sin(t * math.pi) * 26
        local isDouble = engine.isDouble(anim.tile)
        local scale = 1.35 - 0.35 * ease
        if isDouble then
          drawTile(x, y, 18, 36, anim.tile, true, { scale = scale })
        else
          drawTile(x, y, 36, 18, anim.tile, false,
            { flip = slot.flip, scale = scale })
        end
      end
    end
  end
  if lastAction ~= "" and state == "game" then
    love.graphics.setFont(fonts.small)
    love.graphics.setColor(1, 1, 1, 0.88)
    love.graphics.printf(lastAction, 60, 318, 350, "center")
  end
end

local function drawHand()
  local view = viewSeat()
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(1, 1, 1, 0.9)
  if state == "passconsole" then
    love.graphics.printf("Mano oculta hasta que cojas la consola",
      24, 420, 442, "center")
    return
  end
  if not view or not players[view] or not players[view].hand then
    love.graphics.printf("Tu mano aparecerá en tu turno",
      24, 420, 442, "center")
    return
  end
  local hand = players[view].hand
  local label = playerName(view)
    .. " · pareja " .. (view % 2 == 1 and "A" or "B")
    .. " · " .. engine.handPoints(hand) .. " puntos en mano"
  love.graphics.printf(label, 24, 414, 442, "center")
  local tileW, tileH, gap = 40, 62, 5
  local totalW = #hand * tileW + math.max(0, #hand - 1) * gap
  local x0 = 235 - totalW / 2 + tileW / 2
  local legal = {}
  if view == currentSeat then
    for _, move in ipairs(engine.legalMoves(hand, board, forcedTile())) do
      legal[move.index] = true
    end
  end
  for i, tile in ipairs(hand) do
    local x = x0 + (i - 1) * (tileW + gap)
    local y = 368
    local selected = humanCanAct() and i == cursor
    if selected then y = y - 10 end
    local highlight = nil
    if selected then highlight = { 1, 1, 1 }
    elseif hintMove and hintMove.index == i then
      highlight = { 0.4, 0.95, 0.5 }
    elseif legal[i] and humanCanAct() then
      highlight = { 0.4, 0.95, 0.5 }
    end
    local shown = phase ~= "deal"
    if shown then
      drawTile(x, y, tileW, tileH, tile, true, {
        highlight = highlight,
        dim = humanCanAct() and not legal[i],
        scale = selected and 1.08 or 1,
      })
    else
      drawTile(x, y, tileW, tileH, nil, true, { faceDown = true })
    end
    if selected then
      love.graphics.setColor(1, 1, 1)
      love.graphics.polygon("fill", x - 8, y - tileH / 2 - 18,
        x + 8, y - tileH / 2 - 18, x, y - tileH / 2 - 8)
    end
  end
end

local function drawGame()
  love.graphics.setFont(fonts.title)
  love.graphics.setColor(1, 1, 1)
  love.graphics.print("Dominó", 24, 14)
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.75, 0.78, 0.85)
  local modeLabel = mode == "lan"
    and "LAN · parejas 1+3 contra 2+4"
    or ("Parejas · IA " .. engine.LEVELS[opts.level].label)
  love.graphics.print(modeLabel, 185, 28)
  love.graphics.print("Select+Start salir", 500, 28)
  drawTable()
  drawScoreboard()
  drawHand()
  love.graphics.setFont(fonts.mid)
  love.graphics.setColor(1, 0.92, 0.65)
  love.graphics.printf(message, 24, 436, 442, "center")
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.82, 0.85, 0.92)
  local prompt = ""
  if state == "handover" then
    prompt = mode == "lan"
      and "A listo para la siguiente mano · B salir"
      or "A siguiente mano · B menú"
  elseif state == "matchover" then
    prompt = mode == "lan" and "A revancha · B salir"
      or "A revancha · B menú"
  elseif state == "passconsole" then
    prompt = "A ya tengo la consola"
  elseif humanCanAct() then
    local p = currentPlayer()
    if not engine.canPlay(p.hand, board, forcedTile()) then
      prompt = "Y pasar"
    elseif chosenEnd then
      prompt = "X cambiar extremo · A poner a la "
        .. (chosenEnd == "L" and "izquierda" or "derecha")
    else
      prompt = "Cruceta ficha · A poner · X jugable"
        .. (mode == "local" and " · L1 pista" or "")
    end
  end
  love.graphics.printf(prompt, 24, 460, 592, "center")

  if state == "passconsole" then
    love.graphics.setColor(0, 0, 0, 0.72)
    love.graphics.rectangle("fill", 0, 0, W, H)
    love.graphics.setColor(1, 1, 1)
    love.graphics.setFont(fonts.title)
    love.graphics.printf("Turno de " .. playerName(currentSeat),
      0, 170, W, "center")
    love.graphics.setFont(fonts.mid)
    love.graphics.printf(
      "Pásale la consola sin que vea tu mano.\nA cuando la tengas.",
      0, 230, W, "center")
  elseif state == "handover" or state == "matchover" then
    love.graphics.setColor(0, 0, 0, 0.45)
    love.graphics.rectangle("fill", 0, 0, W, H)
    love.graphics.setColor(0.12, 0.13, 0.18, 0.97)
    love.graphics.rectangle("fill", 62, 62, 516, 356, 14, 14)
    love.graphics.setFont(fonts.big)
    love.graphics.setColor(1, 1, 1)
    love.graphics.printf(message, 78, 74, 484, "center")
    local y = 138
    for seat = 1, 4 do
      local p = players[seat]
      love.graphics.setColor(SEAT_COLORS[seat])
      love.graphics.circle("fill", 96, y + 12, 8)
      love.graphics.setFont(fonts.mid)
      love.graphics.setColor(1, 1, 1)
      love.graphics.print(playerName(seat)
        .. " (pareja " .. (seat % 2 == 1 and "A" or "B") .. ")"
        .. (isOwnSeat(seat) and " (tú)" or ""), 112, y)
      if p.hand then
        love.graphics.printf(engine.handPoints(p.hand) .. " pts",
          486, y, 72, "right")
        for i, tile in ipairs(p.hand) do
          drawTile(126 + (i - 1) * 34, y + 38, 30, 15, tile, false)
        end
        if #p.hand == 0 then
          love.graphics.setFont(fonts.small)
          love.graphics.setColor(0.4, 0.95, 0.5)
          love.graphics.print("sin fichas: ¡dominó!", 112, y + 30)
        end
      end
      if readySet[seat] then
        love.graphics.setFont(fonts.tiny)
        love.graphics.setColor(0.4, 0.95, 0.5)
        love.graphics.print("listo", 486, y + 30)
      end
      y = y + 62
    end
    love.graphics.setFont(fonts.big)
    love.graphics.setColor(1, 0.92, 0.65)
    love.graphics.printf(teamLabel(1) .. " " .. scores[1]
      .. " — " .. scores[2] .. " " .. teamLabel(2),
      78, 386, 484, "center")
  elseif state == "pause" then
    love.graphics.setColor(0, 0, 0, 0.62)
    love.graphics.rectangle("fill", 0, 0, W, H)
    love.graphics.setColor(1, 1, 1)
    love.graphics.setFont(fonts.title)
    love.graphics.printf("Pausa", 0, 140, W, "center")
    love.graphics.setFont(fonts.mid)
    local lines = mode == "lan"
      and "B seguir\nX abandonar la mesa (la IA lleva tu asiento)\nA salir al menú"
      or "B seguir\nX reiniciar la partida\nA salir al menú (queda guardada)"
    love.graphics.printf(lines, 0, 205, W, "center")
  end
end

local function drawMenu()
  love.graphics.setFont(fonts.title)
  love.graphics.setColor(1, 1, 1)
  love.graphics.print("Dominó", 36, 14)
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.75, 0.78, 0.85)
  love.graphics.print(
    "Por parejas · 28 fichas · Select+Start salir", 36, 54)
  love.graphics.setFont(fonts.mid)
  local y0, rowH = 80, 22
  for i, item in ipairs(menuItems) do
    local y = y0 + (i - 1) * rowH
    if i == menuSel then
      love.graphics.setColor(0.22, 0.34, 0.62)
      love.graphics.rectangle("fill", 28, y - 3, 356, 21, 6, 6)
      love.graphics.setColor(1, 1, 1)
    else
      love.graphics.setColor(0.82, 0.85, 0.92)
    end
    love.graphics.print(item.label, 40, y)
  end
  -- Vista previa: una cadena sobre el tapete.
  local th = theme()
  love.graphics.setColor(th.rim)
  love.graphics.rectangle("fill", 402, 80, 214, 218, 14, 14)
  love.graphics.setColor(th.felt)
  love.graphics.rectangle("fill", 410, 88, 198, 202, 10, 10)
  local demo = {
    { a = 6, b = 6 }, { a = 6, b = 3 }, { a = 3, b = 3 },
    { a = 3, b = 0 }, { a = 0, b = 5 },
  }
  local xs = { 448, 478, 508, 538, 568 }
  for i, tile in ipairs(demo) do
    if engine.isDouble(tile) then
      drawTile(xs[i], 150, 22, 44, tile, true)
    else
      drawTile(xs[i], 150, 44, 22, tile, false)
    end
  end
  local handDemo = {
    { a = 6, b = 5 }, { a = 4, b = 4 }, { a = 2, b = 1 },
    { a = 0, b = 0 },
  }
  for i, tile in ipairs(handDemo) do
    drawTile(452 + (i - 1) * 40, 224, 34, 54, tile, true)
  end
  love.graphics.setFont(fonts.tiny)
  love.graphics.setColor(1, 1, 1, 0.9)
  love.graphics.printf("Sale el doble seis\nQuien no puede, pasa\n"
    .. "Cierre: menos puntos gana",
    410, 252, 198, "center")
  love.graphics.setColor(0.65, 0.68, 0.78)
  love.graphics.printf("A elegir · L/R o cruceta cambiar\n"
    .. "Parejas: 1+3 contra 2+4", 402, 312, 214, "center")
  if message ~= "" then
    love.graphics.setFont(fonts.small)
    love.graphics.setColor(1, 0.9, 0.6)
    love.graphics.print(message, 36, 452)
  end
end

local function drawLan()
  love.graphics.setFont(fonts.title)
  love.graphics.setColor(1, 1, 1)
  love.graphics.print(state == "lanwait" and "LAN: mesa de dominó"
    or state == "ipedit" and "LAN: IP del anfitrión"
    or "LAN: unirse", 36, 30)
  love.graphics.setFont(fonts.mid)
  if state == "lanwait" then
    love.graphics.print(lanStatus, 36, 104)
    if lanRole == "host" then
      love.graphics.print("Humanos en la mesa: " .. lanHumanCount()
        .. " de 4", 36, 146)
      love.graphics.print("IA de relleno: " .. lanAiCount()
        .. "  (L/R para cambiar; la mesa es de 4)", 36, 178)
      love.graphics.print("Partida a " .. opts.target .. " puntos",
        36, 210)
      if lanMyIp then
        love.graphics.setFont(fonts.small)
        love.graphics.setColor(0.75, 0.78, 0.85)
        love.graphics.print("Tu IP: " .. lanMyIp
          .. "\nLas demás consolas: LAN: unirse, misma Wi-Fi.\n"
          .. "Si no te encuentran, que metan tu IP a mano.",
          36, 252)
      end
      love.graphics.setFont(fonts.mid)
      love.graphics.setColor(1, 1, 1)
      love.graphics.print("A empezar la partida · B cancelar", 36, 410)
    else
      love.graphics.print("Humanos: " .. lanLobby.players
        .. " · IA de relleno: " .. lanLobby.ai
        .. " · a " .. lanLobby.target .. " puntos", 36, 150)
      love.graphics.setFont(fonts.small)
      love.graphics.setColor(0.75, 0.78, 0.85)
      love.graphics.print(
        "El anfitrión empieza cuando la mesa esté completa.",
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
    love.graphics.print(
      "Cruceta izquierda/derecha bloque · arriba/abajo número\n"
      .. "A conectar · B atrás", 36, 280)
  else
    local rows = {}
    for _, d in ipairs(lanDiscovered) do
      rows[#rows + 1] = "Mesa en " .. d.ip .. " (" .. d.players
        .. " humanos, a " .. d.target .. " puntos)"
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
function love.setDeckQueueForTest(list)
  deckQueue = {}
  for _, deck in ipairs(list or {}) do
    local tiles = {}
    for _, s in ipairs(deck) do
      tiles[#tiles + 1] = engine.parseTile(s)
    end
    deckQueue[#deckQueue + 1] = tiles
  end
end
function love.getStateForTest()
  local counts, types = {}, {}
  for seat = 1, 4 do
    counts[seat] = players[seat] and players[seat].count or -1
    types[seat] = players[seat] and players[seat].type or "off"
  end
  local view = viewSeat()
  local legalCount = -1
  if currentPlayer() and currentPlayer().hand then
    legalCount = #engine.legalMoves(currentPlayer().hand, board,
      forcedTile())
  end
  return {
    state = state, phase = phase, mode = mode, level = opts.level,
    menu = menuItems[menuSel] and menuItems[menuSel].label or nil,
    menuCount = #menuItems, menuSel = menuSel,
    menuLabels = (function()
      local t = {}
      for i, m in ipairs(menuItems) do t[i] = m.label end
      return t
    end)(),
    seats = table.concat(opts.seats, ","),
    types = table.concat(types, ","),
    hand = handNo, opener = openerSeat, turn = currentSeat,
    scores = { scores[1], scores[2] }, target = opts.target,
    board = engine.boardToString(board), boardCount = #board,
    counts = counts, cursor = cursor, chosenEnd = chosenEnd,
    passStreak = passStreak, legalCount = legalCount,
    viewHand = view and players[view] and players[view].hand
      and engine.handToString(players[view].hand) or "",
    handWinnerTeam = handResult and handResult.winnerTeam or nil,
    handPoints = handResult and handResult.points or nil,
    handKind = handResult and handResult.kind or nil,
    matchWinnerTeam = matchWinnerTeam,
    theme = opts.theme, tileStyle = opts.tileStyle,
    lanAi = opts.lanAi, lanRole = lanRole, lanSeat = lanMySeat,
    lanPlayers = lanHumanCount(), message = message,
    lanStatus = lanStatus,
  }
end
