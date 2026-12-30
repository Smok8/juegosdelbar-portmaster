-- Los chinos para PortMaster (v1, Smok).
-- Juego propio en LÖVE en el estilo de Juegos del bar: español,
-- 640x480, todo con mando, sin assets externos. De 2 a 4 jugadores
-- mezclando humanos e IA en la misma consola (con pase de consola
-- para esconder el puño) o LAN hasta 4 consolas con manos ocultas.
-- Cada uno esconde 0..3 monedas, se canta el total por turnos sin
-- repetir número y gana la mano quien acierta. Partidas a 2 o 5
-- manos, o a retirar moneda. La IA farolea y recuerda cómo escondes
-- y cómo cantas.
-- Controles (rótulos físicos H700, índices raw, una sola fuente):
--   Cruceta/stick elegir   A confirmar / seguir
--   L1 pista (solo local)  B/Start pausa
--   L/R en menús cambiar   Select+Start salir
-- Sin JIT, como el resto de la colección de mesa.
if jit then jit.off() end
local engine = require("engine")
local lan = require("lan")

local W, H = 640, 480
local BTN = { A = 4, B = 5, Y = 6, X = 7, L1 = 8, R1 = 9, SELECT = 10, START = 11 }
local fonts, sounds
local state = "menu" -- menu|game|pause|roundover|matchover|lanwait|lanjoin|ipedit
local menuItems, menuSel = {}, 1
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
local COIN_STYLES = {
  { id = "oro", label = "Monedas de oro", body = { 0.92, 0.72, 0.25 },
    edge = { 0.62, 0.45, 0.12 }, ink = { 0.45, 0.32, 0.08 } },
  { id = "plata", label = "Monedas de plata", body = { 0.82, 0.84, 0.88 },
    edge = { 0.52, 0.55, 0.60 }, ink = { 0.35, 0.38, 0.44 } },
  { id = "cobre", label = "Monedas de cobre", body = { 0.78, 0.45, 0.28 },
    edge = { 0.52, 0.28, 0.16 }, ink = { 0.40, 0.20, 0.10 } },
  { id = "euro", label = "Monedas bicolor", body = { 0.90, 0.76, 0.38 },
    edge = { 0.78, 0.80, 0.84 }, ink = { 0.45, 0.36, 0.12 } },
}
local SEAT_LABEL = { human = "Humano", ai = "IA", off = "Vacío" }
local SEAT_COLORS = {
  { 0.85, 0.30, 0.25 }, { 0.25, 0.50, 0.90 },
  { 0.30, 0.75, 0.40 }, { 0.90, 0.65, 0.20 },
}
local SKIN = {
  { 0.96, 0.76, 0.60 }, { 0.88, 0.64, 0.47 },
  { 0.72, 0.50, 0.36 }, { 0.55, 0.38, 0.27 },
}
local opts = {
  seats = { "human", "ai", "off", "off" }, level = "medio",
  mode = "manos5", lanAi = 0, joinIp = "192.168.1.100",
  theme = "verde", coinStyle = "oro", sound = true,
}
local mode = "local" -- local|lan
local players, activeSeats, order = {}, {}, {}
local hand, starterSeat, callPos, currentSeat = 1, 1, 1, 1
local phase = "hide" -- hide|pass|call|reveal
local hidden, calls, taken, maxes = {}, {}, {}, {}
local hideQueue, hidePos, choice = {}, 1, 1
local message, hintText, hintTimer = "", nil, 0
local aiTimer, revealTimer = nil, 0
local handWinner, matchWinner, readySet = nil, nil, {}
local stats = { wins = { 0, 0, 0, 0 }, draws = 0, matches = 0 }
local hatPrev, repeatTimer = "c", 0
local timeNow = 0
-- LAN
local lanRole, lanServer, lanConn, lanBuf = nil, nil, nil, ""
local lanClients, lanMySeat = {}, nil
local lanUdp, lanAnnounceTimer, lanDiscovered = nil, 0, {}
local lanMyIp, lanStatus = nil, ""
local lanLobby = { players = 1, ai = 0, mode = "manos5" }
local ipOctets, ipSel, savedSel = { 192, 168, 1, 100 }, 1, 1

local function theme()
  for _, t in ipairs(THEMES) do if t.id == opts.theme then return t end end
  return THEMES[1]
end
local function coinStyle()
  for _, t in ipairs(COIN_STYLES) do
    if t.id == opts.coinStyle then return t end
  end
  return COIN_STYLES[1]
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
local function localHumans()
  local n = 0
  for _, s in ipairs(activeSeats) do
    if players[s].type == "human" then n = n + 1 end
  end
  return n
end
local function maxTotal()
  local t = 0
  for _, s in ipairs(activeSeats) do t = t + (maxes[s] or 3) end
  return t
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
local function makeClink()
  local rate = 22050
  local data = love.sound.newSoundData(math.floor(rate * 0.16), rate, 16, 1)
  for i = 0, data:getSampleCount() - 1 do
    local t = i / rate
    local env = math.exp(-t * 55)
    local v = math.sin(2 * math.pi * 3400 * t) * 0.5
      + math.sin(2 * math.pi * 5100 * t) * 0.3
      + math.sin(2 * math.pi * 7200 * t) * 0.2
    data:setSample(i, v * env * 0.55)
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
    "mode=" .. opts.mode, "lan_ai=" .. opts.lanAi,
    "join_ip=" .. opts.joinIp, "theme=" .. opts.theme,
    "coin_style=" .. opts.coinStyle,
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
    if engine.MODES[kv.mode] then opts.mode = kv.mode end
    local la = tonumber(kv.lan_ai)
    if la and la >= 0 and la <= 2 then opts.lanAi = la end
    if kv.join_ip and kv.join_ip:match("^%d+%.%d+%.%d+%.%d+$") then
      opts.joinIp = kv.join_ip
    end
    for _, t in ipairs(THEMES) do
      if t.id == kv.theme then opts.theme = t.id end
    end
    for _, t in ipairs(COIN_STYLES) do
      if t.id == kv.coin_style then opts.coinStyle = t.id end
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

-- Guardado entre manos: marcador y monedas, nunca puños secretos.
local function saveMatch()
  if mode ~= "local" or state == "matchover" then return end
  local lines = { "v1", "level=" .. opts.level, "mode=" .. opts.mode,
    "hand=" .. hand, "starter=" .. starterSeat }
  for seat = 1, 4 do
    local p = players[seat]
    if p then
      lines[#lines + 1] = string.format("p%d=%s,%d,%d,%d", seat, p.type,
        p.score, p.coins, p.resigned and 1 or 0)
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
  if not kv.hand then return nil end
  local seats = {}
  for seat = 1, 4 do
    local raw = kv["p" .. seat]
    if raw then
      local typ, score, coins, resigned =
        raw:match("^(%a+),(%d+),(%d+),([01])$")
      if typ == "human" or typ == "ai" then
        seats[seat] = { type = typ, score = tonumber(score),
          coins = tonumber(coins), resigned = resigned == "1" }
      end
    end
  end
  local active = 0
  for _ in pairs(seats) do active = active + 1 end
  if active < 2 then return nil end
  return { kv = kv, seats = seats }
end

-- Flujo de partida ---------------------------------------------------------
local lanBroadcast, lanRelay, checkReady, applyResign
local function positionOf(seat)
  for i, s in ipairs(order) do if s == seat then return i end end
  return 1
end
local function aiContext(seat)
  return { seat = seat, active = activeSeats, maxes = maxes,
    level = opts.level, memory = players[seat].memory,
    position = positionOf(seat), hidden = hidden[seat],
    taken = taken, calls = calls }
end

local function beginCallPhase()
  phase = "call"
  callPos = 1
  currentSeat = order[1]
  choice = math.floor(maxTotal() / 2)
  while taken[choice] and choice < maxTotal() do choice = choice + 1 end
  message = "Puños cerrados. Canta " .. playerName(currentSeat)
  play("clink", 0.9)
  if players[currentSeat].type == "ai"
    and (mode == "local" or lanRole == "host") then
    aiTimer = 0.8
  end
end

local function allHidden()
  for _, s in ipairs(activeSeats) do
    if hidden[s] == nil then return false end
  end
  return true
end

local advanceHide
local function setHidden(seat, coins)
  hidden[seat] = coins
  play("clink", 1.1)
  if mode == "lan" and lanRole == "host" then
    lanBroadcast(string.format("HIDDEN hand=%d player=%d", hand, seat))
  end
  if allHidden() then beginCallPhase() else advanceHide() end
end

function advanceHide()
  -- Siguiente asiento que aún no ha escondido.
  while hidePos <= #hideQueue and hidden[hideQueue[hidePos]] ~= nil do
    hidePos = hidePos + 1
  end
  if hidePos > #hideQueue then
    if allHidden() then beginCallPhase() end
    return
  end
  local seat = hideQueue[hidePos]
  currentSeat = seat
  if mode == "lan" then
    if seat == lanMySeat then
      phase = "hide"; choice = math.min(1, maxes[seat])
      message = "Esconde tus monedas: cruceta y A"
    elseif players[seat].type == "ai" and lanRole == "host" then
      phase = "hide"; aiTimer = 0.6
      message = playerName(seat) .. " esconde su puño…"
    else
      phase = "hide"
      message = "Esperando puños… (" .. playerName(seat) .. ")"
    end
    return
  end
  if players[seat].type == "ai" then
    phase = "hide"; aiTimer = 0.6
    message = playerName(seat) .. " esconde su puño…"
  elseif localHumans() > 1 then
    phase = "pass"
    message = "Pasa la consola a " .. playerName(seat)
  else
    phase = "hide"; choice = math.min(1, maxes[seat])
    message = "Esconde tus monedas: cruceta y A"
  end
end

local function setupHand()
  order = engine.callOrder(activeSeats, starterSeat)
  hidden, calls, taken, maxes = {}, {}, {}, {}
  for _, s in ipairs(activeSeats) do
    maxes[s] = engine.maxHide(opts.mode, players[s].coins)
  end
  hideQueue = {}
  for _, s in ipairs(order) do hideQueue[#hideQueue + 1] = s end
  hidePos = 1
  handWinner, readySet = nil, {}
  hintText = nil
  phase = "hide"
  saveMatch()
  advanceHide()
end

local function startMatch(types, starter)
  players, activeSeats = {}, {}
  for seat = 1, 4 do
    if types[seat] and types[seat] ~= "off" then
      players[seat] = { type = types[seat], score = 0, coins = 3,
        resigned = false, memory = engine.newMemory() }
      activeSeats[#activeSeats + 1] = seat
    end
  end
  hand, starterSeat = 1, starter
  matchWinner = nil
  state = "game"
  message = "Mano 1. Abre " .. playerName(starterSeat)
  setupHand()
end

local function finishHand()
  local winner, total = engine.handWinner(hidden, calls, activeSeats)
  handWinner = winner
  -- La IA aprende de lo que escondió y cantó cada rival.
  for _, s in ipairs(activeSeats) do
    if players[s].type == "ai" then
      for _, o in ipairs(activeSeats) do
        if o ~= s then
          engine.observe(players[s].memory, o, hidden[o], calls[o])
        end
      end
    end
  end
  if winner then
    players[winner].score = players[winner].score + 1
    if opts.mode == "retirar" then
      players[winner].coins = players[winner].coins - 1
    end
    message = "¡Hay " .. total .. "! Gana la mano "
      .. playerName(winner)
    play("win")
  else
    message = "Hay " .. total .. " y nadie lo cantó. Mano en blanco"
    play("lose")
  end
  local target = engine.MODES[opts.mode].target
  matchWinner = nil
  if opts.mode == "retirar" then
    if winner and players[winner].coins <= 0 then matchWinner = winner end
  elseif winner and players[winner].score >= target then
    matchWinner = winner
  end
  revealTimer = 0
  phase = "reveal"
  if matchWinner then
    state = "matchover"
    stats.wins[matchWinner] = stats.wins[matchWinner] + 1
    stats.matches = stats.matches + 1
    saveStats()
    if mode == "local" then
      pcall(function() love.filesystem.remove("partida.txt") end)
    end
    message = message .. ". ¡Partida para "
      .. playerName(matchWinner) .. "!"
  else
    state = "roundover"
    if not winner then stats.draws = stats.draws + 1; saveStats() end
    saveMatch()
  end
  if mode == "lan" and lanRole == "host" then
    local h, c = {}, {}
    for seat = 1, 4 do
      h[seat] = hidden[seat] ~= nil and tostring(hidden[seat]) or "-"
      c[seat] = calls[seat] ~= nil and tostring(calls[seat]) or "-"
    end
    lanBroadcast(string.format(
      "REVEAL hand=%d hidden=%s calls=%s winner=%d",
      hand, table.concat(h), table.concat(c, ","), handWinner or 0))
  end
end

local function applyCall(seat, call)
  if phase ~= "call" or seat ~= currentSeat then return false end
  if not engine.validCall(call, taken, maxTotal()) then return false end
  calls[seat] = call
  taken[call] = true
  play("click", 1.2)
  message = playerName(seat) .. " canta " .. call
  if callPos >= #order then
    if mode == "lan" and lanRole == "guest" then
      phase = "reveal"; revealTimer = 0
      message = "Abriendo puños…"
    else
      finishHand()
    end
    return true
  end
  callPos = callPos + 1
  currentSeat = order[callPos]
  choice = math.floor(maxTotal() / 2)
  while taken[choice] and choice < maxTotal() do choice = choice + 1 end
  while taken[choice] and choice > 0 do choice = choice - 1 end
  if players[currentSeat].type == "ai"
    and (mode == "local" or lanRole == "host") then
    aiTimer = 0.9
  end
  return true
end

local function nextHandOrRematch()
  if state == "matchover" then
    local types = {}
    for seat = 1, 4 do
      types[seat] = players[seat] and players[seat].type or "off"
    end
    startMatch(types, activeSeats[1])
    return
  end
  hand = hand + 1
  local idx = 1
  for i, s in ipairs(activeSeats) do if s == starterSeat then idx = i end end
  starterSeat = activeSeats[idx % #activeSeats + 1]
  state = "game"
  message = "Mano " .. hand .. ". Abre " .. playerName(starterSeat)
  setupHand()
end

function checkReady()
  if mode ~= "lan" then return end
  if state ~= "roundover" and state ~= "matchover" then return end
  for _, s in ipairs(activeSeats) do
    if players[s].type == "human" and not readySet[s] then return end
  end
  nextHandOrRematch()
end

local function pressNext()
  if mode == "lan" then
    if lanMySeat then
      readySet[lanMySeat] = true
      lanBroadcast("NEXT player=" .. lanMySeat)
      message = "Esperando a los demás…"
      checkReady()
    end
  else
    nextHandOrRematch()
  end
end

function applyResign(seat, source)
  local p = players[seat]
  if not p or p.resigned then return end
  p.resigned = true
  if mode == "lan" and source == "local" then
    lanBroadcast("RESIGN player=" .. seat)
  end
  -- En LAN el asiento pasa a la IA y la mesa sigue; en local,
  -- si era el único humano, la partida se cierra.
  if mode == "lan" then
    p.type = "ai"
    message = playerName(seat) .. " se va; la IA lleva su puño"
    if state == "game" and phase == "hide" and hidden[seat] == nil
      and lanRole == "host" then
      aiTimer = 0.5
    elseif state == "game" and phase == "call"
      and currentSeat == seat and lanRole == "host" then
      aiTimer = 0.5
    elseif state == "roundover" or state == "matchover" then
      readySet[seat] = true
      checkReady()
    end
  else
    message = playerName(seat) .. " abandona la mesa"
    state, matchWinner = "matchover", nil
  end
end

local function aiAct()
  if state ~= "game" then return end
  if phase == "hide" then
    local seat = hideQueue[hidePos]
    if not seat or players[seat].type ~= "ai" then
      -- En LAN puede haber IA esperando fuera de la cola local.
      for _, s in ipairs(activeSeats) do
        if players[s].type == "ai" and hidden[s] == nil then
          seat = s; break
        end
      end
      if not seat then return end
    end
    setHidden(seat, engine.chooseHidden(aiContext(seat)))
  elseif phase == "call" and players[currentSeat].type == "ai" then
    local call = engine.chooseCall(aiContext(currentSeat))
    if mode == "lan" and lanRole == "host" then
      lanBroadcast(string.format("CALL hand=%d player=%d call=%d",
        hand, currentSeat, call))
    end
    applyCall(currentSeat, call)
  end
end

-- Menú ---------------------------------------------------------------------
local function buildMenu()
  menuItems = {}
  if loadSave() then
    menuItems[#menuItems + 1] = { label = "Continuar partida",
      action = "continue" }
  end
  menuItems[#menuItems + 1] = { label = "Jugar en esta consola",
    action = "play" }
  menuItems[#menuItems + 1] = { label = "LAN: crear mesa (hasta 4)",
    action = "lancreate" }
  menuItems[#menuItems + 1] = { label = "LAN: unirse a una mesa",
    action = "lanjoin" }
  for seat = 1, 4 do
    menuItems[#menuItems + 1] = {
      label = "Asiento " .. seat .. ": " .. SEAT_LABEL[opts.seats[seat]],
      action = "seat" .. seat }
  end
  menuItems[#menuItems + 1] = { label = "Nivel IA: "
    .. engine.LEVELS[opts.level].label, action = "level" }
  menuItems[#menuItems + 1] = { label = "Partida: "
    .. engine.MODES[opts.mode].label, action = "mode" }
  menuItems[#menuItems + 1] = { label = "IA de relleno en LAN: "
    .. opts.lanAi, action = "lanai" }
  menuItems[#menuItems + 1] = { label = "Tapete: " .. theme().label,
    action = "theme" }
  menuItems[#menuItems + 1] = { label = "Monedas: " .. coinStyle().label,
    action = "coinstyle" }
  menuItems[#menuItems + 1] = { label = "Sonido: "
    .. (opts.sound and "sí" or "no"), action = "sound" }
  menuItems[#menuItems + 1] = { label = "Marcador histórico: "
    .. table.concat(stats.wins, " · ") .. " (manos en blanco "
    .. stats.draws .. ")", action = "stats" }
  menuItems[#menuItems + 1] = { label = "Salir", action = "quit" }
  menuSel = math.max(1, math.min(menuSel, #menuItems))
end
local function cycleList(list, current, dir)
  local i = 1
  for j, v in ipairs(list) do if v == current then i = j end end
  return list[(i - 1 + dir) % #list + 1]
end
local lanCreate, lanJoinScreen
local function menuAdjust(dir)
  local item = menuItems[menuSel]
  if not item then return end
  local a = item.action
  if a:match("^seat") then
    local seat = tonumber(a:sub(5))
    opts.seats[seat] = cycleList({ "human", "ai", "off" },
      opts.seats[seat], dir)
  elseif a == "level" then
    opts.level = cycleList(engine.LEVEL_ORDER, opts.level, dir)
  elseif a == "mode" then
    opts.mode = cycleList(engine.MODE_ORDER, opts.mode, dir)
  elseif a == "lanai" then opts.lanAi = (opts.lanAi + dir) % 3
  elseif a == "theme" then opts.theme = cycleIn(THEMES, opts.theme, dir)
  elseif a == "coinstyle" then
    opts.coinStyle = cycleIn(COIN_STYLES, opts.coinStyle, dir)
  elseif a == "sound" then opts.sound = not opts.sound
  else return end
  saveSettings(); buildMenu(); play("click")
end
local function startLocal(fromSave)
  mode, lanMySeat = "local", nil
  if fromSave then
    local kv = fromSave.kv
    if engine.LEVELS[kv.level] then opts.level = kv.level end
    if engine.MODES[kv.mode] then opts.mode = kv.mode end
    local types = {}
    for seat, data in pairs(fromSave.seats) do types[seat] = data.type end
    startMatch(types, tonumber(kv.starter) or activeSeats[1] or 1)
    hand = tonumber(kv.hand) or 1
    for seat, data in pairs(fromSave.seats) do
      players[seat].score = data.score
      players[seat].coins = data.coins
      players[seat].resigned = data.resigned
    end
    -- La mano guardada se rehace: los puños nunca se guardan.
    setupHand()
    message = "Partida recuperada: mano " .. hand
      .. " (se rehace el puño)"
    return
  end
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
  local types, first = {}, 1
  for seat = 1, 4 do types[seat] = opts.seats[seat] end
  for seat = 1, 4 do
    if types[seat] ~= "off" then first = seat; break end
  end
  startMatch(types, first)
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
  return math.min(opts.lanAi, math.max(0, 4 - lanHumanCount()))
end
local function lanSendLobby()
  if lanRole ~= "host" then return end
  lanLobby = { players = lanHumanCount(), ai = lanAiCount(),
    mode = opts.mode }
  local line = string.format("LOBBY players=%d ai=%d mode=%s",
    lanLobby.players, lanLobby.ai, lanLobby.mode)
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
function lanRelay(line, exceptSeat)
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
  lanLobby = { players = 1, ai = lanAiCount(), mode = opts.mode }
  print("[chinos] LAN host ip=" .. tostring(lanMyIp)
    .. " mode=" .. opts.mode)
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
  print("[chinos] LAN connect " .. ip .. " -> " .. tostring(conn)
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
  lanLobby = { players = 2, ai = 0, mode = opts.mode }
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
  for seat = 1, humans do
    types[seat] = "human"; seats[#seats + 1] = "H"
  end
  for seat = humans + 1, humans + ai do
    types[seat] = "ai"; seats[#seats + 1] = "A"
  end
  local seatsStr = table.concat(seats)
  for _, c in ipairs(lanClients) do
    pcall(function()
      c.conn:send(string.format(
        "START you=%d mode=%s starter=1 seats=%s\n",
        c.seat, opts.mode, seatsStr))
    end)
  end
  if lanUdp then pcall(function() lanUdp:close() end); lanUdp = nil end
  if lanServer then pcall(function() lanServer:close() end)
    lanServer = nil end
  startMatch(types, 1)
  message = "Mesa LAN de " .. (humans + ai) .. ". " .. message
end

local function lanHandle(msg, fromSeat)
  if msg.type == "lobby" and lanRole == "guest" then
    lanLobby = { players = msg.players, ai = msg.ai, mode = msg.mode }
    if engine.MODES[msg.mode] then opts.mode = msg.mode end
    lanStatus = "En la mesa: " .. msg.players .. " humanos"
      .. (msg.ai > 0 and (" + " .. msg.ai .. " IA") or "")
      .. ". Esperando al anfitrión…"
  elseif msg.type == "start" and lanRole == "guest" then
    lanMySeat = msg.you
    if engine.MODES[msg.mode] then opts.mode = msg.mode end
    local types = {}
    for seat = 1, #msg.seats do
      types[seat] = msg.seats:sub(seat, seat) == "A" and "ai" or "human"
    end
    startMatch(types, msg.starter)
    message = "Mesa LAN: eres el asiento " .. msg.you .. ". " .. message
  elseif msg.type == "hide" and lanRole == "host" then
    -- Solo el anfitrión recibe puños; valida y avisa sin enseñar.
    if fromSeat ~= msg.player or msg.hand ~= hand or phase ~= "hide"
      or hidden[msg.player] ~= nil
      or msg.coins > (maxes[msg.player] or 3) then return end
    setHidden(msg.player, msg.coins)
  elseif msg.type == "hidden" and lanRole == "guest" then
    if msg.hand == hand and hidden[msg.player] == nil then
      hidden[msg.player] = -1 -- cerrado, sin saber cuántas
      message = playerName(msg.player) .. " ya cerró el puño"
      if allHidden() then beginCallPhase() end
    end
  elseif msg.type == "call" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    if msg.hand ~= hand then return end
    if applyCall(msg.player, msg.call) and lanRole == "host" then
      lanRelay(string.format("CALL hand=%d player=%d call=%d",
        msg.hand, msg.player, msg.call), fromSeat)
    end
  elseif msg.type == "reveal" and lanRole == "guest" then
    if msg.hand ~= hand then return end
    for seat = 1, 4 do
      local ch = msg.hidden:sub(seat, seat)
      if ch ~= "-" then hidden[seat] = tonumber(ch) end
      if msg.calls[seat] and msg.calls[seat] >= 0 then calls[seat] = msg.calls[seat] end
    end
    if state == "game" then finishHand() end
  elseif msg.type == "next" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    readySet[msg.player] = true
    if lanRole == "host" then
      lanRelay("NEXT player=" .. msg.player, fromSeat)
    end
    message = playerName(msg.player) .. " quiere seguir"
    checkReady()
  elseif msg.type == "resign" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    if lanRole == "host" then
      lanRelay("RESIGN player=" .. msg.player, fromSeat)
    end
    applyResign(msg.player, "remote")
  end
end

local function lanPoll(dt)
  if lanRole == "host" and lanServer then
    lanAnnounceTimer = lanAnnounceTimer - dt
    if lanAnnounceTimer <= 0 and lanUdp and lanMyIp then
      lanAnnounceTimer = 1
      local packet = lan.encodeAnnounce(lanMyIp, lan.TCP_PORT,
        opts.mode, lanHumanCount())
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
        print("[chinos] LAN guest seat=" .. seat)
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
          found.seen, found.mode, found.players =
            love.timer.getTime(), ann.mode, ann.players
        else
          lanDiscovered[#lanDiscovered + 1] = { ip = ann.ip,
            port = ann.port, mode = ann.mode, players = ann.players,
            seen = love.timer.getTime() }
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
            or state == "roundover" or state == "matchover" then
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
local function myHideTurn()
  if state ~= "game" or phase ~= "hide" then return false end
  if mode == "lan" then
    return hidden[lanMySeat] == nil
  end
  local seat = hideQueue[hidePos]
  return seat and players[seat].type == "human"
end
local function myCallTurn()
  if state ~= "game" or phase ~= "call" then return false end
  if players[currentSeat].type ~= "human" then return false end
  if mode == "lan" then return currentSeat == lanMySeat end
  return true
end

local function pressA()
  if state == "menu" then menuActivate()
  elseif state == "pause" then
    if mode == "lan" then
      if lanMySeat then applyResign(lanMySeat, "local") end
      lanClose()
    else
      saveMatch()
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
  elseif state == "game" and phase == "pass" then
    local seat = hideQueue[hidePos]
    phase = "hide"; choice = math.min(1, maxes[seat])
    message = playerName(seat) .. ": esconde tus monedas"
    play("click")
  elseif myHideTurn() then
    if mode == "lan" and lanRole == "guest" then
      hidden[lanMySeat] = choice
      lanBroadcast(string.format("HIDE hand=%d player=%d coins=%d",
        hand, lanMySeat, choice))
      play("clink")
      message = "Puño cerrado. Esperando a los demás…"
      if allHidden() then beginCallPhase() end
    elseif mode == "lan" and lanRole == "host" then
      setHidden(lanMySeat, choice)
    else
      setHidden(hideQueue[hidePos], choice)
    end
  elseif myCallTurn() then
    if taken[choice] then
      play("error"); message = "Ese número ya está cantado"
      return
    end
    if mode == "lan" then
      lanBroadcast(string.format("CALL hand=%d player=%d call=%d",
        hand, currentSeat, choice))
    end
    applyCall(currentSeat, choice)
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
      local types = {}
      for seat = 1, 4 do
        types[seat] = players[seat] and players[seat].type or "off"
      end
      startMatch(types, activeSeats[1])
    end
  end
end
local function pressL1()
  if state == "menu" then menuAdjust(-1); return end
  if state == "lanwait" and lanRole == "host" then
    opts.lanAi = (opts.lanAi + 2) % 3
    saveSettings(); lanSendLobby(); play("click"); return
  end
  if mode == "local" and myCallTurn() then
    local ctx = aiContext(currentSeat)
    ctx.level = "dificil"
    ctx.memory = engine.newMemory()
    local suggestion = engine.chooseCall(ctx)
    hintText = "Pista: yo cantaba " .. suggestion
    hintTimer = 3
    message = hintText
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
    if myHideTurn() then
      local seat = mode == "lan" and lanMySeat or hideQueue[hidePos]
      choice = math.max(0, math.min(maxes[seat], choice + df))
      play("clink", 1.3)
    elseif myCallTurn() then
      local nxt = choice + df
      while nxt >= 0 and nxt <= maxTotal() and taken[nxt] do
        nxt = nxt + df
      end
      if nxt >= 0 and nxt <= maxTotal() then
        choice = nxt; play("click", 1.4)
      else
        play("error")
      end
    end
  end
end

function love.load()
  math.randomseed(os.time())
  fonts = {
    small = love.graphics.newFont(14),
    normal = love.graphics.newFont(18),
    big = love.graphics.newFont(30),
    huge = love.graphics.newFont(46),
  }
  sounds = {
    click = makeTone(660, 0.07, 0.35),
    clink = makeClink(),
    error = makeTone(180, 0.16, 0.4),
    win = makeTone(880, 0.35, 0.45),
    lose = makeTone(240, 0.3, 0.4),
  }
  loadSettings()
  buildMenu()
  print("[chinos] listo 640x480")
end

function love.joystickpressed(joystick, button)
  local pad = love.joystick.getJoysticks()[1]
  if pad and pad:isDown(BTN.SELECT) and button == BTN.START then
    love.event.quit(); return
  end
  if button == BTN.A then pressA()
  elseif button == BTN.B then pressB()
  elseif button == BTN.X then pressX()
  elseif button == BTN.L1 then pressL1()
  elseif button == BTN.R1 then pressR1()
  elseif button == BTN.START then
    if state == "game" then state = "pause"; play("click")
    elseif state == "pause" then state = "game"; play("click") end
  end
end
function love.joystickreleased() end
function love.keypressed(key)
  if key == "escape" then pressB()
  elseif key == "return" or key == "space" then pressA()
  elseif key == "up" then moveCursor(0, -1)
  elseif key == "down" then moveCursor(0, 1)
  elseif key == "left" then moveCursor(-1, 0)
  elseif key == "right" then moveCursor(1, 0)
  elseif key == "x" then pressX()
  elseif key == "l" then pressL1()
  elseif key == "r" then pressR1() end
end

function love.update(dt)
  timeNow = timeNow + dt
  if hintTimer > 0 then hintTimer = hintTimer - dt end
  lanPoll(dt)
  if aiTimer then
    aiTimer = aiTimer - dt
    if aiTimer <= 0 then aiTimer = nil; aiAct() end
  end
  if phase == "reveal" then revealTimer = revealTimer + dt end
  -- Cruceta y stick con repetición.
  local pad = love.joystick.getJoysticks()[1]
  local hat = "c"
  if pad then
    hat = pad:getHat(1) or "c"
    if hat == "c" then
      local ax, ay = pad:getAxis(1) or 0, pad:getAxis(2) or 0
      if ax < -0.55 then hat = "l" elseif ax > 0.55 then hat = "r"
      elseif ay < -0.55 then hat = "u" elseif ay > 0.55 then hat = "d" end
    end
  end
  if hat ~= hatPrev then
    hatPrev = hat; repeatTimer = 0.34
    if hat == "l" then moveCursor(-1, 0)
    elseif hat == "r" then moveCursor(1, 0)
    elseif hat == "u" then moveCursor(0, -1)
    elseif hat == "d" then moveCursor(0, 1) end
  elseif hat ~= "c" then
    repeatTimer = repeatTimer - dt
    if repeatTimer <= 0 then
      repeatTimer = 0.13
      if hat == "l" then moveCursor(-1, 0)
      elseif hat == "r" then moveCursor(1, 0)
      elseif hat == "u" then moveCursor(0, -1)
      elseif hat == "d" then moveCursor(0, 1) end
    end
  end
end

-- Dibujo -------------------------------------------------------------------
local function text(str, x, y, font, color, align, width)
  love.graphics.setFont(font or fonts.normal)
  love.graphics.setColor(color or { 0.96, 0.94, 0.88 })
  if align then
    love.graphics.printf(str, x, y, width or 200, align)
  else
    love.graphics.print(str, x, y)
  end
end
local function drawCoin(cx, cy, r)
  local st = coinStyle()
  love.graphics.setColor(0, 0, 0, 0.25)
  love.graphics.circle("fill", cx + 2, cy + 3, r)
  love.graphics.setColor(st.edge)
  love.graphics.circle("fill", cx, cy, r)
  love.graphics.setColor(st.body)
  love.graphics.circle("fill", cx, cy, r * 0.82)
  love.graphics.setColor(st.ink)
  love.graphics.setLineWidth(2)
  love.graphics.circle("line", cx, cy, r * 0.62)
  love.graphics.setFont(fonts.small)
  love.graphics.printf("1", cx - r, cy - 9, r * 2, "center")
end
local function drawFist(cx, cy, seat, openAmount, shake)
  local skin = SKIN[seat]
  local dark = { skin[1] * 0.72, skin[2] * 0.72, skin[3] * 0.72 }
  local dx = shake and math.sin(timeNow * 18 + seat * 2) * 3 or 0
  local dy = shake and math.cos(timeNow * 15 + seat) * 2 or 0
  cx, cy = cx + dx, cy + dy
  -- Puño de la manga con el color del asiento.
  love.graphics.setColor(SEAT_COLORS[seat])
  love.graphics.rectangle("fill", cx - 34, cy + 30, 68, 26, 8, 8)
  love.graphics.setColor(0, 0, 0, 0.25)
  love.graphics.ellipse("fill", cx + 3, cy + 58, 48, 10)
  if openAmount < 0.5 then
    -- Puño cerrado: dorso y cuatro nudillos.
    love.graphics.setColor(skin)
    love.graphics.rectangle("fill", cx - 42, cy - 26, 84, 62, 22, 22)
    for i = 0, 3 do
      local fx = cx - 31 + i * 21
      love.graphics.setColor(skin)
      love.graphics.circle("fill", fx, cy - 24, 13)
      love.graphics.setColor(dark)
      love.graphics.setLineWidth(2)
      love.graphics.arc("line", "open", fx, cy - 24, 13,
        math.pi * 0.15, math.pi * 0.85)
    end
    love.graphics.setColor(dark)
    love.graphics.setLineWidth(3)
    love.graphics.line(cx - 38, cy + 8, cx + 38, cy + 8)
    -- Pulgar cruzado.
    love.graphics.setColor(skin)
    love.graphics.ellipse("fill", cx + 30, cy + 14, 15, 22)
    love.graphics.setColor(dark)
    love.graphics.ellipse("line", cx + 30, cy + 14, 15, 22)
  else
    -- Mano abierta con las monedas en la palma.
    love.graphics.setColor(skin)
    love.graphics.ellipse("fill", cx, cy + 6, 46, 36)
    for i = 0, 3 do
      local fx = cx - 33 + i * 22
      love.graphics.rectangle("fill", fx - 8, cy - 44, 16, 34, 8, 8)
    end
    love.graphics.ellipse("fill", cx + 46, cy + 16, 13, 22)
    local n = hidden[seat]
    if n and n > 0 then
      local layouts = {
        { { 0, 4 } },
        { { -19, 6 }, { 19, 6 } },
        { { 0, -6 }, { -21, 12 }, { 21, 12 } },
      }
      local positions = layouts[n]
      for i = 1, n do
        drawCoin(cx + positions[i][1], cy + positions[i][2], 17)
      end
    elseif n == 0 then
      text("vacía", cx - 40, cy - 6, fonts.small, dark, "center", 80)
    end
  end
end
local SEAT_POS = {
  [2] = { { 170, 245 }, { 470, 245 } },
  [3] = { { 320, 300 }, { 150, 180 }, { 490, 180 } },
  [4] = { { 150, 295 }, { 150, 170 }, { 490, 170 }, { 490, 295 } },
}
local function seatPos(index)
  local layout = SEAT_POS[#activeSeats] or SEAT_POS[4]
  return layout[index]
end
local function drawScoreboard()
  love.graphics.setColor(0, 0, 0, 0.45)
  love.graphics.rectangle("fill", 0, 0, W, 58)
  text("Los chinos · mano " .. hand .. " · "
    .. engine.MODES[opts.mode].label, 14, 6, fonts.normal)
  local x = 14
  for _, seat in ipairs(activeSeats) do
    local p = players[seat]
    love.graphics.setColor(SEAT_COLORS[seat])
    love.graphics.circle("fill", x + 7, 42, 7)
    local label = playerName(seat) .. " "
    if opts.mode == "retirar" then
      label = label .. string.rep("●", p.coins)
        .. " (" .. p.score .. ")"
    else
      label = label .. p.score
    end
    if calls[seat] ~= nil then label = label .. " canta " .. calls[seat] end
    text(label, x + 18, 32, fonts.small)
    x = x + 18 + fonts.small:getWidth(label) + 16
  end
end
local function drawGame()
  local th = theme()
  love.graphics.setColor(th.rim)
  love.graphics.rectangle("fill", 0, 0, W, H)
  love.graphics.setColor(th.felt)
  love.graphics.rectangle("fill", 18, 66, W - 36, H - 84, 22, 22)
  love.graphics.setColor(th.dark)
  love.graphics.setLineWidth(3)
  love.graphics.rectangle("line", 34, 82, W - 68, H - 116, 16, 16)
  drawScoreboard()
  local openAmount = phase == "reveal"
    and math.min(1, revealTimer / 0.7) or 0
  for i, seat in ipairs(activeSeats) do
    local pos = seatPos(i)
    local isCurrent = state == "game"
      and ((phase == "call" and seat == currentSeat)
        or (phase ~= "call" and phase ~= "reveal"
          and seat == hideQueue[hidePos]))
    if isCurrent then
      love.graphics.setColor(1, 0.9, 0.4, 0.35
        + 0.15 * math.sin(timeNow * 6))
      love.graphics.circle("fill", pos[1], pos[2], 72)
    end
    if handWinner == seat and phase == "reveal" then
      love.graphics.setColor(1, 0.85, 0.3, 0.5)
      love.graphics.circle("fill", pos[1], pos[2], 78)
    end
    drawFist(pos[1], pos[2], seat, openAmount,
      phase == "hide" or phase == "pass")
    text(playerName(seat), pos[1] - 70, pos[2] + 62, fonts.small,
      { 0.97, 0.95, 0.9 }, "center", 140)
    if hidden[seat] ~= nil and phase ~= "reveal" then
      text("puño cerrado", pos[1] - 70, pos[2] - 78, fonts.small,
        { 0.9, 0.9, 0.8 }, "center", 140)
    end
    if calls[seat] ~= nil then
      love.graphics.setColor(0.97, 0.96, 0.92)
      love.graphics.circle("fill", pos[1] + 58, pos[2] - 52, 24)
      love.graphics.setColor(SEAT_COLORS[seat])
      love.graphics.setLineWidth(3)
      love.graphics.circle("line", pos[1] + 58, pos[2] - 52, 24)
      text(tostring(calls[seat]), pos[1] + 34, pos[2] - 66,
        fonts.big, { 0.15, 0.15, 0.18 }, "center", 48)
    end
  end
  -- Mensaje central.
  love.graphics.setColor(0, 0, 0, 0.5)
  love.graphics.rectangle("fill", 70, 404, 500, 32, 10, 10)
  text(message, 80, 410, fonts.normal, { 0.98, 0.96, 0.9 },
    "center", 480)
  if state == "game" and phase == "pass" then
    love.graphics.setColor(0, 0, 0, 0.72)
    love.graphics.rectangle("fill", 0, 0, W, H)
    text("Pasa la consola a", 120, 170, fonts.big, nil, "center", 400)
    text(playerName(hideQueue[hidePos]), 120, 212, fonts.huge,
      SEAT_COLORS[hideQueue[hidePos]], "center", 400)
    text("Los demás, sin mirar. Pulsa A cuando estés listo",
      70, 292, fonts.normal, nil, "center", 500)
  elseif state == "game" and myHideTurn() then
    local seat = mode == "lan" and lanMySeat or hideQueue[hidePos]
    for v = 0, maxes[seat] do
      local cx = 320 + (v - maxes[seat] / 2) * 80
      if v == choice then
        love.graphics.setColor(1, 0.9, 0.4, 0.45)
        love.graphics.circle("fill", cx, 368, 34)
      end
      if v == 0 then
        love.graphics.setColor(0.9, 0.9, 0.85)
        love.graphics.setLineWidth(3)
        love.graphics.circle("line", cx, 368, 22)
        text("0", cx - 20, 356, fonts.big, nil, "center", 40)
      else
        for i = 1, v do
          drawCoin(cx + (i - (v + 1) / 2) * 26, 368, 16)
        end
      end
    end
  elseif state == "game" and myCallTurn() then
    local mt = maxTotal()
    for v = 0, mt do
      local cx = 320 + (v - mt / 2) * 46
      if v == choice then
        love.graphics.setColor(1, 0.9, 0.4, 0.55)
        love.graphics.circle("fill", cx, 368, 23)
      end
      love.graphics.setColor(taken[v] and { 0.45, 0.45, 0.45 }
        or { 0.97, 0.96, 0.92 })
      love.graphics.circle("fill", cx, 368, 18)
      text(tostring(v), cx - 19, 357, fonts.normal,
        taken[v] and { 0.75, 0.75, 0.75 } or { 0.15, 0.15, 0.18 },
        "center", 38)
      if taken[v] then
        love.graphics.setColor(0.8, 0.25, 0.2)
        love.graphics.setLineWidth(3)
        love.graphics.line(cx - 12, 356, cx + 12, 380)
      end
    end
    local own = hidden[currentSeat]
    if own ~= nil and own >= 0 then
      text("Tu puño: " .. own, 250, 330, fonts.small,
        { 0.95, 0.93, 0.85 }, "center", 140)
    end
  end
  if state == "roundover" or state == "matchover" then
    text(state == "matchover"
      and "A revancha · B menú"
      or "A siguiente mano · B menú",
      170, 432, fonts.normal, { 0.98, 0.96, 0.9 }, "center", 300)
  elseif state == "game" then
    text("Cruceta elegir · A confirmar · L1 pista · Start pausa",
      120, 446, fonts.small, { 0.9, 0.9, 0.85 }, "center", 400)
  end
  if state == "pause" then
    love.graphics.setColor(0, 0, 0, 0.72)
    love.graphics.rectangle("fill", 0, 0, W, H)
    text("Pausa", 220, 150, fonts.huge, nil, "center", 200)
    text("B / Start seguir", 170, 232, fonts.normal, nil, "center", 300)
    text(mode == "lan" and "A salir de la mesa"
      or "A guardar y salir al menú", 170, 266, fonts.normal, nil,
      "center", 300)
    text(mode == "lan" and "X retirarse (te lleva la IA)"
      or "X reiniciar partida", 170, 300, fonts.normal, nil,
      "center", 300)
  end
end

local function drawMenu()
  local th = theme()
  love.graphics.setColor(0.09, 0.10, 0.14)
  love.graphics.rectangle("fill", 0, 0, W, H)
  text("LOS CHINOS", 24, 14, fonts.huge, { 0.97, 0.93, 0.82 })
  text("Monedas en el puño · canta el total · 2 a 4 · LAN",
    26, 68, fonts.small, { 0.8, 0.82, 0.88 })
  -- Vista previa de la mesa.
  love.graphics.setColor(th.rim)
  love.graphics.rectangle("fill", 404, 104, 214, 252, 16, 16)
  love.graphics.setColor(th.felt)
  love.graphics.rectangle("fill", 414, 114, 194, 232, 12, 12)
  local savedHidden = hidden
  hidden = { 2, 1, 3, 0 }
  drawFist(470, 180, 1, 0, false)
  drawFist(552, 180, 2, 0, false)
  drawFist(470, 292, 3, 1, false)
  drawFist(552, 292, 4, 0, false)
  hidden = savedHidden
  drawCoin(511, 238, 20)
  text("¿Cuántas hay?", 424, 366, fonts.small, nil, "center", 174)
  local y = 104
  for i, item in ipairs(menuItems) do
    if i == menuSel then
      love.graphics.setColor(0.20, 0.45, 0.75)
      love.graphics.rectangle("fill", 18, y - 2, 368, 24, 6, 6)
    end
    text(item.label, 26, y, fonts.small,
      i == menuSel and { 1, 1, 1 } or { 0.82, 0.84, 0.88 })
    y = y + 24
  end
  if message ~= "" then
    text(message, 24, 444, fonts.small, { 0.95, 0.85, 0.55 })
  end
  text("Cruceta elegir · L/R cambiar · A confirmar",
    330, 444, fonts.small, { 0.7, 0.72, 0.78 })
end

local function drawLan()
  love.graphics.setColor(0.09, 0.10, 0.14)
  love.graphics.rectangle("fill", 0, 0, W, H)
  text(state == "lanwait" and "LAN: mesa de los chinos"
    or state == "ipedit" and "LAN: IP del anfitrión"
    or "LAN: unirse", 24, 18, fonts.big)
  if state == "lanwait" then
    if lanRole == "host" then
      text("Tu IP: " .. tostring(lanMyIp or "sin red"), 24, 84,
        fonts.normal)
      text("Humanos en la mesa: " .. lanHumanCount()
        .. " · IA de relleno: " .. lanAiCount()
        .. " · " .. engine.MODES[opts.mode].label, 24, 122,
        fonts.normal)
      text("L/R ajustar IA · A empezar (mínimo 2) · B cancelar",
        24, 160, fonts.normal)
    else
      text(lanStatus, 24, 84, fonts.normal)
      text("Humanos: " .. lanLobby.players .. " · IA: "
        .. lanLobby.ai .. " · "
        .. (engine.MODES[lanLobby.mode]
          and engine.MODES[lanLobby.mode].label or ""), 24, 122,
        fonts.normal)
      text("B salir", 24, 160, fonts.normal)
    end
    if lanStatus ~= "" and lanRole == "host" then
      text(lanStatus, 24, 204, fonts.small, { 0.95, 0.85, 0.55 })
    end
  elseif state == "ipedit" then
    text("Cruceta: elegir y cambiar · A guardar · B volver", 24, 84,
      fonts.normal)
    for i = 1, 4 do
      local x = 120 + (i - 1) * 110
      if i == ipSel then
        love.graphics.setColor(0.20, 0.45, 0.75)
        love.graphics.rectangle("fill", x - 8, 150, 92, 54, 8, 8)
      end
      text(tostring(ipOctets[i]), x, 162, fonts.big, nil, "center", 76)
      if i < 4 then text(".", x + 82, 162, fonts.big) end
    end
  else
    text("Mesas encontradas en tu Wi-Fi:", 24, 84, fonts.normal)
    local y = 122
    local rows = {}
    for _, d in ipairs(lanDiscovered) do
      rows[#rows + 1] = d.ip .. " · " .. d.players .. " humanos · "
        .. (engine.MODES[d.mode] and engine.MODES[d.mode].label or "")
    end
    rows[#rows + 1] = "Conectar a " .. opts.joinIp .. " (guardada)"
    rows[#rows + 1] = "Escribir IP a mano…"
    for i, row in ipairs(rows) do
      if i == savedSel then
        love.graphics.setColor(0.20, 0.45, 0.75)
        love.graphics.rectangle("fill", 18, y - 3, 520, 28, 6, 6)
      end
      text(row, 26, y, fonts.normal)
      y = y + 34
    end
    if lanStatus ~= "" then
      text(lanStatus, 24, y + 12, fonts.small, { 0.95, 0.85, 0.55 })
    end
    text("A conectar · B volver", 24, 444, fonts.small,
      { 0.7, 0.72, 0.78 })
  end
end

function love.draw()
  if state == "menu" then drawMenu()
  elseif state == "lanwait" or state == "lanjoin"
    or state == "ipedit" then drawLan()
  else drawGame() end
end

-- Ganchos de prueba (harness con mando falso) ------------------------------
function love.getStateForTest()
  local labels = {}
  for i, item in ipairs(menuItems) do labels[i] = item.label end
  local scores, coins, callsOut, hiddenOut = {}, {}, {}, {}
  for seat = 1, 4 do
    scores[seat] = players[seat] and players[seat].score or 0
    coins[seat] = players[seat] and players[seat].coins or 0
    callsOut[seat] = calls[seat] or -1
    hiddenOut[seat] = hidden[seat] or -1
  end
  local seats = {}
  for seat = 1, 4 do seats[seat] = opts.seats[seat] end
  return {
    state = state, phase = phase, menuLabels = labels,
    menuSel = menuSel, menuCount = #menuItems,
    seats = table.concat(seats, ","), level = opts.level,
    modeOpt = opts.mode, theme = opts.theme,
    coinStyle = opts.coinStyle, players = #activeSeats,
    hand = hand, starter = starterSeat, turn = currentSeat,
    choice = choice, message = message, scores = scores,
    coins = coins, calls = callsOut, hidden = hiddenOut,
    handWinner = handWinner or 0, matchWinner = matchWinner or 0,
    lanSeat = lanMySeat or 0, lanPlayers = lanHumanCount(),
    lanStatus = lanStatus,
  }
end
