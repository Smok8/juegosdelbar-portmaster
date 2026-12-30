-- Hundir los barcos para PortMaster (v1, Smok).
-- Juego propio en LÖVE en el estilo de Juegos del bar: español,
-- 640x480, todo con mando, sin assets externos. Flota clásica
-- 5-4-3-3-2 en 10x10, barcos sin tocarse ni en diagonal.
-- Contra la IA en tres niveles (caza, objetivo y densidad de
-- probabilidad con memoria de tocados), dos jugadores en la misma
-- consola con pase para no ver la flota rival, y LAN entre dos
-- consolas con tableros ocultos y anfitrión de árbitro.
-- Controles (rótulos físicos H700, índices raw, una sola fuente):
--   Cruceta/stick mover cursor   A colocar / disparar / confirmar
--   X girar barco                Y flota al azar (colocando)
--   B deshacer barco / pausa     L1 pista (solo local)
--   L/R en menús cambiar         Start pausa · Select+Start salir
-- Sin JIT, como el resto de la colección de mesa.
if jit then jit.off() end
local engine = require("engine")
local lan = require("lan")

local W, H = 640, 480
local BTN = { A = 4, B = 5, Y = 6, X = 7, L1 = 8, R1 = 9, SELECT = 10, START = 11 }
local SPEED = os.getenv("BARCOS_FAST") and 10 or 1
local fonts, sounds
local state = "menu" -- menu|game|pause|over|lanwait|lanjoin|ipedit
local menuItems, menuSel = {}, 1
local THEMES = {
  { id = "profundo", label = "Mar profundo",
    sea = { 0.07, 0.30, 0.52 }, sea2 = { 0.05, 0.22, 0.42 },
    grid = { 0.35, 0.62, 0.85 }, foam = { 0.75, 0.90, 1.0 },
    frame = { 0.16, 0.20, 0.28 } },
  { id = "turquesa", label = "Mar turquesa",
    sea = { 0.08, 0.55, 0.58 }, sea2 = { 0.05, 0.42, 0.48 },
    grid = { 0.45, 0.85, 0.82 }, foam = { 0.88, 1.0, 0.98 },
    frame = { 0.35, 0.26, 0.16 } },
  { id = "atardecer", label = "Atardecer",
    sea = { 0.20, 0.32, 0.55 }, sea2 = { 0.42, 0.25, 0.42 },
    grid = { 0.85, 0.62, 0.45 }, foam = { 1.0, 0.85, 0.62 },
    frame = { 0.30, 0.18, 0.14 } },
  { id = "papel", label = "Papel cuadriculado",
    sea = { 0.92, 0.93, 0.88 }, sea2 = { 0.86, 0.88, 0.82 },
    grid = { 0.45, 0.62, 0.85 }, foam = { 0.35, 0.50, 0.75 },
    frame = { 0.55, 0.42, 0.28 } },
  { id = "noche", label = "Noche cerrada",
    sea = { 0.04, 0.10, 0.22 }, sea2 = { 0.02, 0.06, 0.15 },
    grid = { 0.25, 0.42, 0.62 }, foam = { 0.65, 0.82, 0.95 },
    frame = { 0.10, 0.12, 0.18 } },
}
local SHIP_STYLES = {
  { id = "naval", label = "Gris naval", hull = { 0.42, 0.47, 0.52 },
    deck = { 0.62, 0.67, 0.72 }, accent = { 0.85, 0.35, 0.25 } },
  { id = "verde", label = "Verde militar", hull = { 0.30, 0.42, 0.28 },
    deck = { 0.48, 0.58, 0.42 }, accent = { 0.90, 0.75, 0.30 } },
  { id = "madera", label = "Madera", hull = { 0.48, 0.32, 0.18 },
    deck = { 0.68, 0.50, 0.32 }, accent = { 0.92, 0.88, 0.78 } },
  { id = "rojo", label = "Rojo bar", hull = { 0.62, 0.22, 0.20 },
    deck = { 0.80, 0.42, 0.36 }, accent = { 0.95, 0.85, 0.45 } },
}
local opts = {
  mode = "ai", level = "medio", repeatHit = true,
  joinIp = "192.168.1.100", theme = "profundo", shipStyle = "naval",
  sound = true,
}
local mode = "local" -- local|lan
local types = { "human", "ai" }
local fleets, shotsBy = { {}, {} }, { {}, {} }
local sunkBy = { {}, {} } -- hundidos que conoce cada atacante
local phase = "place" -- place|pass|battle|anim|waitfleet
local placer, shipIdx, horiz = 1, 1, true
local cursor = { x = 5, y = 5 }
local cursors = { { x = 5, y = 5 }, { x = 5, y = 5 } }
local turn, starter, winner = 1, 1, nil
local message, hintCell, hintTimer = "", nil, 0
local aiTimer, anim, particles = nil, nil, {}
local stats = { wins = { 0, 0 }, matches = 0 }
local hatPrev, repeatTimer, timeNow = "c", 0, 0
local bannerT = 0
-- LAN
local lanRole, lanServer, lanConn, lanBuf = nil, nil, nil, ""
local lanClient, lanMySeat = nil, nil
local lanUdp, lanAnnounceTimer, lanDiscovered = nil, 0, {}
local lanMyIp, lanStatus = nil, ""
local lanLobby = { players = 1, repeatHit = true }
local lanReady, readySet = { false, false }, {}
local ipOctets, ipSel, savedSel = { 192, 168, 1, 100 }, 1, 1

local function theme()
  for _, t in ipairs(THEMES) do if t.id == opts.theme then return t end end
  return THEMES[1]
end
local function shipStyle()
  for _, t in ipairs(SHIP_STYLES) do
    if t.id == opts.shipStyle then return t end
  end
  return SHIP_STYLES[1]
end
local function cycleIn(list, id, dir)
  local i = 1
  for j, t in ipairs(list) do if t.id == id then i = j end end
  return list[(i - 1 + dir) % #list + 1].id
end
local function playerName(seat)
  if types[seat] == "ai" then return "La máquina" end
  if mode == "lan" then
    return seat == lanMySeat and "Tú" or "Rival LAN"
  end
  if opts.mode == "ai" and seat == 1 then return "Tú" end
  return "Jugador " .. seat
end
local function viewSeat()
  if mode == "lan" then return lanMySeat or 1 end
  if phase == "place" or phase == "pass" then return placer end
  if types[turn] == "human" then return turn end
  return 1
end
local function setMessage(m)
  message = m; bannerT = 0
end

-- Sonido sintetizado ------------------------------------------------------
local function makeTone(freq, dur, vol, slide)
  local rate = 22050
  local data = love.sound.newSoundData(math.floor(rate * dur), rate, 16, 1)
  for i = 0, data:getSampleCount() - 1 do
    local t = i / rate
    local f = slide and (freq + slide * t) or freq
    local env = math.exp(-t * 6)
    data:setSample(i, math.sin(2 * math.pi * f * t) * vol * env)
  end
  return love.audio.newSource(data, "static")
end
local function makeNoise(dur, vol, lowpass)
  local rate = 22050
  local data = love.sound.newSoundData(math.floor(rate * dur), rate, 16, 1)
  local last = 0
  for i = 0, data:getSampleCount() - 1 do
    local t = i / rate
    local white = math.random() * 2 - 1
    last = last + lowpass * (white - last)
    local env = math.exp(-t * 5) * math.min(1, t * 60)
    data:setSample(i, last * vol * env)
  end
  return love.audio.newSource(data, "static")
end
local function makeSplash()
  local rate = 22050
  local data = love.sound.newSoundData(math.floor(rate * 0.45), rate, 16, 1)
  local last = 0
  for i = 0, data:getSampleCount() - 1 do
    local t = i / rate
    local white = math.random() * 2 - 1
    last = last + 0.35 * (white - last)
    local env = math.exp(-t * 7) * math.min(1, t * 40)
    local drop = math.sin(2 * math.pi * (900 - t * 900) * t) * 0.18
      * math.exp(-t * 12)
    data:setSample(i, (last * 0.8 + drop) * env)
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

-- Partículas ---------------------------------------------------------------
local function spawnParticles(x, y, kind)
  local conf = {
    splash = { n = 26, col = { 0.85, 0.95, 1.0 }, sp = 90, grav = 260,
      life = 0.7, r = 2.6 },
    boom = { n = 34, col = { 1.0, 0.55, 0.20 }, sp = 150, grav = 120,
      life = 0.8, r = 3.4 },
    smoke = { n = 16, col = { 0.35, 0.35, 0.38 }, sp = 45, grav = -55,
      life = 1.3, r = 5 },
    bubbles = { n = 22, col = { 0.80, 0.95, 1.0 }, sp = 35, grav = -90,
      life = 1.1, r = 2.2 },
    confetti = { n = 70, col = { 1.0, 0.85, 0.35 }, sp = 220, grav = 300,
      life = 1.6, r = 3 },
  }
  local c = conf[kind]
  if not c then return end
  for _ = 1, c.n do
    local a = math.random() * math.pi * 2
    local sp = c.sp * (0.3 + math.random() * 0.9)
    particles[#particles + 1] = {
      x = x, y = y, vx = math.cos(a) * sp,
      vy = math.sin(a) * sp - c.sp * 0.45,
      t = 0, life = c.life * (0.6 + math.random() * 0.7),
      col = c.col, grav = c.grav, r = c.r * (0.6 + math.random() * 0.8),
      kind = kind,
    }
  end
end

-- Guardado -----------------------------------------------------------------
local function saveSettings()
  pcall(function() love.filesystem.write("ajustes.txt", table.concat({
    "mode=" .. opts.mode, "level=" .. opts.level,
    "repeat=" .. (opts.repeatHit and "1" or "0"),
    "join_ip=" .. opts.joinIp, "theme=" .. opts.theme,
    "ship_style=" .. opts.shipStyle,
    "sound=" .. (opts.sound and "1" or "0") }, "\n") .. "\n") end)
end
local function saveStats()
  pcall(function() love.filesystem.write("marcador.txt", string.format(
    "%d %d %d\n", stats.wins[1], stats.wins[2], stats.matches)) end)
end
local function loadSettings()
  local content = love.filesystem.read("ajustes.txt")
  if content then
    local kv = {}
    for k, v in content:gmatch("([%w_]+)=([^\n\r]+)") do kv[k] = v end
    if kv.mode == "ai" or kv.mode == "2p" then opts.mode = kv.mode end
    if engine.LEVELS[kv.level] then opts.level = kv.level end
    if kv["repeat"] == "0" then opts.repeatHit = false end
    if kv.join_ip and kv.join_ip:match("^%d+%.%d+%.%d+%.%d+$") then
      opts.joinIp = kv.join_ip
    end
    for _, t in ipairs(THEMES) do
      if t.id == kv.theme then opts.theme = t.id end
    end
    for _, t in ipairs(SHIP_STYLES) do
      if t.id == kv.ship_style then opts.shipStyle = t.id end
    end
    if kv.sound == "0" then opts.sound = false end
  end
  local sc = love.filesystem.read("marcador.txt")
  if sc then
    local a, b, c = sc:match("(%d+) (%d+) (%d+)")
    if a then stats = { wins = { tonumber(a), tonumber(b) },
      matches = tonumber(c) } end
  end
end
local function saveMatch()
  if mode ~= "local" or state == "over" then return end
  if not (engine.fleetComplete(fleets[1])
    and engine.fleetComplete(fleets[2])) then return end
  local lines = { "v1", "mode=" .. opts.mode, "level=" .. opts.level,
    "repeat=" .. (opts.repeatHit and "1" or "0"),
    "turn=" .. turn, "starter=" .. starter,
    "fleet1=" .. engine.encodeFleet(fleets[1]),
    "fleet2=" .. engine.encodeFleet(fleets[2]),
    "shots1=" .. engine.encodeShots(shotsBy[1]),
    "shots2=" .. engine.encodeShots(shotsBy[2]) }
  pcall(function()
    love.filesystem.write("partida.txt", table.concat(lines, "\n") .. "\n")
  end)
end
local function loadSave()
  local content = love.filesystem.read("partida.txt")
  if not content then return nil end
  local kv = {}
  for k, v in content:gmatch("([%w_]+)=([^\n\r]+)") do kv[k] = v end
  local f1, f2 = engine.decodeFleet(kv.fleet1), engine.decodeFleet(kv.fleet2)
  local s1, s2 = engine.decodeShots(kv.shots1), engine.decodeShots(kv.shots2)
  if not (f1 and f2 and s1 and s2) then return nil end
  engine.applyShotsToFleet(f1, s1)
  engine.applyShotsToFleet(f2, s2)
  return { kv = kv, fleets = { f1, f2 }, shots = { s1, s2 } }
end

-- Flujo de partida ---------------------------------------------------------
local lanBroadcast, checkReady, applyResign
local function other(seat) return seat == 1 and 2 or 1 end

local function beginPlacement(seat)
  placer, shipIdx, horiz = seat, 1, true
  cursor = { x = 5, y = 5 }
  if mode == "local" and opts.mode == "2p" then
    phase = "pass"
    setMessage("Pasa la consola a " .. playerName(seat))
  else
    phase = "place"
    setMessage(playerName(seat) .. ": coloca tu flota")
  end
end
local function startMatch(newTypes, newStarter)
  types = newTypes
  fleets, shotsBy = { {}, {} }, { {}, {} }
  sunkBy = { {}, {} }
  starter, turn, winner = newStarter, newStarter, nil
  cursors = { { x = 5, y = 5 }, { x = 5, y = 5 } }
  lanReady, readySet, anim, aiTimer = { false, false }, {}, nil, nil
  state = "game"
  if mode == "lan" then
    beginPlacement(lanMySeat)
    phase = "place"
    setMessage("Coloca tu flota; el rival no la ve")
  elseif types[1] == "human" then
    beginPlacement(1)
  else
    beginPlacement(2)
  end
end
local function beginBattle()
  phase = "battle"
  turn = starter
  cursor = cursors[turn]
  if mode == "local" and opts.mode == "2p" then
    phase = "pass"
    setMessage("Empieza " .. playerName(turn) .. ". Pasa la consola")
  else
    setMessage("¡A disparar! Empieza " .. playerName(turn))
  end
  play("horn")
  saveMatch()
  if types[turn] == "ai" then aiTimer = 1.0 end
end
local function placementDone(seat)
  if mode == "lan" then
    lanReady[seat] = true
    if lanRole == "guest" then
      lanBroadcast("FLEET player=" .. seat .. " fleet="
        .. engine.encodeFleet(fleets[seat]))
      lanBroadcast("READY player=" .. seat)
      phase = "waitfleet"
      setMessage("Flota colocada. Esperando al rival…")
    else
      lanBroadcast("READY player=" .. seat)
      phase = "waitfleet"
      setMessage("Flota colocada. Esperando al rival…")
      if lanReady[1] and lanReady[2] then
        lanBroadcast("BEGIN starter=" .. starter)
        beginBattle()
      end
    end
    return
  end
  if seat == 1 and types[2] == "human" then
    beginPlacement(2)
  elseif seat == 1 and types[2] == "ai" then
    fleets[2] = engine.randomFleet()
    beginBattle()
  else
    beginBattle()
  end
end

-- Disparos y animación -----------------------------------------------------
local function boardOrigin(which)
  -- which: "own" izquierda, "enemy" derecha (batalla)
  if which == "own" then return 42, 128, 25 end
  return 356, 128, 25
end
local function cellCenter(seatView, shooter, x, y)
  -- Centro en pantalla de la casilla disparada según quién mira.
  local which = shooter == seatView and "enemy" or "own"
  local ox, oy, cs = boardOrigin(which)
  return ox + (x - 0.5) * cs, oy + (y - 0.5) * cs
end

local function applyResult(shooter, x, y, result, shipIdx, cells, win, nxt)
  local target = other(shooter)
  if result == "sunk" and shipIdx and shipIdx > 0 then
    sunkBy[shooter][shipIdx] = true
  end
  if result == "sunk" and cells and #cells > 0 then
    for _, c in ipairs(cells) do
      shotsBy[shooter][engine.key(c.x, c.y)] = "sunk"
    end
    if fleets[target] and fleets[target][shipIdx] then
      fleets[target][shipIdx].hits = fleets[target][shipIdx].len
    end
  else
    shotsBy[shooter][engine.key(x, y)] = result
    if result == "hit" and fleets[target]
      and fleets[target][shipIdx] then
      fleets[target][shipIdx].hits = fleets[target][shipIdx].hits + 1
    end
  end
  local shipName = shipIdx and shipIdx > 0
    and engine.SHIPS[shipIdx].name or nil
  anim = { t = 0, dur = result == "sunk" and 1.5 or 1.0,
    shooter = shooter, x = x, y = y, result = result,
    ship = shipIdx, cells = cells, winner = win, next = nxt,
    impacted = false }
  phase = "anim"
  hintCell = nil
  play("launch")
  local coord = engine.coord(x, y)
  if result == "miss" then
    setMessage(playerName(shooter) .. " dispara a " .. coord .. "… ¡agua!")
  elseif result == "hit" then
    setMessage(playerName(shooter) .. " dispara a " .. coord .. "… ¡tocado!")
  else
    setMessage("¡Tocado y hundido! " .. (shipName or "Barco")
      .. " de " .. playerName(target))
  end
  saveMatch()
end

local function finishAnim()
  local a = anim
  anim = nil
  if a.winner then
    winner = a.shooter
    state = "over"
    phase = "battle"
    stats.wins[winner] = stats.wins[winner] + 1
    stats.matches = stats.matches + 1
    saveStats()
    if mode == "local" then
      pcall(function() love.filesystem.remove("partida.txt") end)
    end
    setMessage("¡Flota hundida! Gana " .. playerName(winner))
    play("win")
    spawnParticles(320, 200, "confetti")
    spawnParticles(180, 260, "confetti")
    spawnParticles(460, 260, "confetti")
    return
  end
  local changed = a.next ~= turn
  turn = a.next
  cursor = cursors[turn]
  phase = "battle"
  if mode == "local" and opts.mode == "2p" and changed then
    phase = "pass"
    setMessage("Turno de " .. playerName(turn) .. ". Pasa la consola")
  elseif types[turn] == "ai" then
    aiTimer = 0.85
  end
  saveMatch()
end

local function localShoot(shooter, x, y)
  local target = other(shooter)
  if shotsBy[shooter][engine.key(x, y)] then
    play("error"); setMessage("Ahí ya disparaste"); return false
  end
  local result, shipIdx, cells, win =
    engine.shoot(fleets[target], shotsBy[shooter], x, y)
  if not result then play("error"); return false end
  local nxt = (result ~= "miss" and opts.repeatHit) and shooter
    or other(shooter)
  if win then nxt = shooter end
  applyResult(shooter, x, y, result, shipIdx or 0, cells, win, nxt)
  return true
end

local function lanShoot(shooter, x, y)
  -- Solo el anfitrión calcula; el invitado pide y espera RESULT.
  if lanRole == "guest" then
    if shotsBy[shooter][engine.key(x, y)] then
      play("error"); setMessage("Ahí ya disparaste"); return
    end
    lanBroadcast(string.format("SHOT player=%d x=%d y=%d", shooter, x, y))
    phase = "waitfleet"
    setMessage("Disparo a " .. engine.coord(x, y) .. "…")
    play("launch")
    return
  end
  local target = other(shooter)
  if shotsBy[shooter][engine.key(x, y)] then
    play("error"); setMessage("Ahí ya disparaste"); return
  end
  local result, shipIdx, cells, win =
    engine.shoot(fleets[target], shotsBy[shooter], x, y)
  if not result then return end
  local nxt = (result ~= "miss" and opts.repeatHit) and shooter
    or other(shooter)
  if win then nxt = shooter end
  local cellStr = "-"
  if cells and #cells > 0 then
    local parts = {}
    for _, c in ipairs(cells) do parts[#parts + 1] = c.x .. "," .. c.y end
    cellStr = table.concat(parts, ";")
  end
  lanBroadcast(string.format(
    "RESULT shooter=%d x=%d y=%d result=%s ship=%d cells=%s "
    .. "winner=%d next=%d", shooter, x, y, result, shipIdx or 0,
    cellStr, win and shooter or 0, nxt))
  applyResult(shooter, x, y, result, shipIdx or 0, cells, win, nxt)
end

local function aiAct()
  if state ~= "game" or phase ~= "battle" or types[turn] ~= "ai" then
    return
  end
  local target = other(turn)
  local remaining = engine.remainingLengths(fleets[target])
  local x, y = engine.chooseShot(opts.level, shotsBy[turn], remaining)
  if x then localShoot(turn, x, y) end
end

local function nextMatch()
  starter = other(starter)
  if mode == "lan" then
    startMatch({ "human", "human" }, starter)
  else
    startMatch(types, starter)
  end
end
function checkReady()
  if mode ~= "lan" or state ~= "over" then return end
  if readySet[1] and readySet[2] then nextMatch() end
end
local function pressNext()
  if mode == "lan" then
    readySet[lanMySeat] = true
    lanBroadcast("NEXT player=" .. lanMySeat)
    setMessage("Esperando la revancha…")
    checkReady()
  else
    nextMatch()
  end
end
function applyResign(seat, source)
  if state == "over" then return end
  if mode == "lan" and source == "local" then
    lanBroadcast("RESIGN player=" .. seat)
  end
  winner = other(seat)
  state = "over"
  anim, aiTimer = nil, nil
  setMessage(playerName(seat) .. " se retira. Gana "
    .. playerName(winner))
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
  menuItems[#menuItems + 1] = { label = "LAN: crear partida (2)",
    action = "lancreate" }
  menuItems[#menuItems + 1] = { label = "LAN: unirse a una partida",
    action = "lanjoin" }
  menuItems[#menuItems + 1] = { label = "Modo: "
    .. (opts.mode == "ai" and "contra la máquina" or "2 jugadores"),
    action = "mode" }
  menuItems[#menuItems + 1] = { label = "Nivel IA: "
    .. engine.LEVELS[opts.level].label, action = "level" }
  menuItems[#menuItems + 1] = { label = "Tocado repite turno: "
    .. (opts.repeatHit and "sí" or "no"), action = "repeat" }
  menuItems[#menuItems + 1] = { label = "Mar: " .. theme().label,
    action = "theme" }
  menuItems[#menuItems + 1] = { label = "Barcos: " .. shipStyle().label,
    action = "shipstyle" }
  menuItems[#menuItems + 1] = { label = "Sonido: "
    .. (opts.sound and "sí" or "no"), action = "sound" }
  menuItems[#menuItems + 1] = { label = "Marcador: Jugador 1 "
    .. stats.wins[1] .. " · Jugador 2/máquina " .. stats.wins[2],
    action = "stats" }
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
  if a == "mode" then opts.mode = opts.mode == "ai" and "2p" or "ai"
  elseif a == "level" then
    opts.level = cycleList(engine.LEVEL_ORDER, opts.level, dir)
  elseif a == "repeat" then opts.repeatHit = not opts.repeatHit
  elseif a == "theme" then opts.theme = cycleIn(THEMES, opts.theme, dir)
  elseif a == "shipstyle" then
    opts.shipStyle = cycleIn(SHIP_STYLES, opts.shipStyle, dir)
  elseif a == "sound" then opts.sound = not opts.sound
  else return end
  saveSettings(); buildMenu(); play("click")
end
local function startLocal(fromSave)
  mode, lanMySeat = "local", nil
  if fromSave then
    local kv = fromSave.kv
    if kv.mode == "ai" or kv.mode == "2p" then opts.mode = kv.mode end
    if engine.LEVELS[kv.level] then opts.level = kv.level end
    opts.repeatHit = kv["repeat"] ~= "0"
    types = { "human", opts.mode == "ai" and "ai" or "human" }
    fleets, shotsBy = fromSave.fleets, fromSave.shots
    sunkBy = { {}, {} }
    for seat = 1, 2 do
      for i, sh in ipairs(fleets[other(seat)]) do
        if sh.hits >= sh.len then sunkBy[seat][i] = true end
      end
    end
    starter = tonumber(kv.starter) or 1
    turn = tonumber(kv.turn) or 1
    winner, anim = nil, nil
    state, phase = "game", "battle"
    cursor = cursors[turn]
    if opts.mode == "2p" then
      phase = "pass"
      setMessage("Partida recuperada. Pasa la consola a "
        .. playerName(turn))
    else
      setMessage("Partida recuperada: turno de " .. playerName(turn))
    end
    if types[turn] == "ai" then aiTimer = 1.0 end
    return
  end
  startMatch({ "human", opts.mode == "ai" and "ai" or "human" }, 1)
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
    stats = { wins = { 0, 0 }, matches = 0 }
    saveStats(); buildMenu(); setMessage("Marcador a cero")
  elseif a == "quit" then love.event.quit()
  else menuAdjust(1) end
end

-- LAN ----------------------------------------------------------------------
local function lanClose()
  if lanConn then pcall(function() lanConn:close() end) end
  if lanServer then pcall(function() lanServer:close() end) end
  if lanUdp then pcall(function() lanUdp:close() end) end
  if lanClient then pcall(function() lanClient.conn:close() end) end
  lanConn, lanServer, lanUdp, lanRole, lanBuf = nil, nil, nil, nil, ""
  lanClient, lanDiscovered, lanMySeat = nil, {}, nil
end
local function lanSendLobby()
  if lanRole ~= "host" or not lanClient then return end
  lanLobby = { players = 2, repeatHit = opts.repeatHit }
  pcall(function() lanClient.conn:send(string.format(
    "LOBBY players=2 repeat=%d\n", opts.repeatHit and 1 or 0)) end)
end
function lanBroadcast(line)
  if mode ~= "lan" then return end
  if lanRole == "host" and lanClient then
    pcall(function() lanClient.conn:send(line .. "\n") end)
  elseif lanConn then
    pcall(function() lanConn:send(line .. "\n") end)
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
  lanLobby = { players = 1, repeatHit = opts.repeatHit }
  print("[barcos] LAN host ip=" .. tostring(lanMyIp))
  lanStatus = "Esperando al rival…"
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
  print("[barcos] LAN connect " .. ip .. " -> " .. tostring(conn)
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
  lanLobby = { players = 2, repeatHit = opts.repeatHit }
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
  if not lanClient then
    lanStatus = "Aún no hay rival conectado"; play("error"); return
  end
  starter = 1
  lanBroadcast(string.format("START you=2 repeat=%d starter=1",
    opts.repeatHit and 1 or 0))
  if lanUdp then pcall(function() lanUdp:close() end); lanUdp = nil end
  if lanServer then pcall(function() lanServer:close() end)
    lanServer = nil end
  startMatch({ "human", "human" }, 1)
end
local function lanHandle(msg, fromSeat)
  if msg.type == "lobby" and lanRole == "guest" then
    lanLobby = { players = msg.players, repeatHit = msg.repeatHit }
    opts.repeatHit = msg.repeatHit
    lanStatus = "En la partida. Esperando al anfitrión…"
  elseif msg.type == "start" and lanRole == "guest" then
    lanMySeat = msg.you
    opts.repeatHit = msg.repeatHit
    startMatch({ "human", "human" }, msg.starter)
  elseif msg.type == "fleet" and lanRole == "host" then
    if fromSeat ~= msg.player or msg.player ~= 2 then return end
    local fleet = engine.decodeFleet(msg.fleet)
    if not fleet then return end
    fleets[2] = fleet
    print("[barcos] flota rival validada (oculta)")
  elseif msg.type == "ready" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    lanReady[msg.player] = true
    if lanRole == "host" and lanReady[1] and lanReady[2]
      and engine.fleetComplete(fleets[2]) then
      lanBroadcast("BEGIN starter=" .. starter)
      beginBattle()
    elseif lanRole == "guest" then
      setMessage("El rival ya colocó su flota")
    end
  elseif msg.type == "begin" and lanRole == "guest" then
    starter = msg.starter
    beginBattle()
  elseif msg.type == "shot" and lanRole == "host" then
    -- Validación completa del árbitro.
    if fromSeat ~= msg.player or state ~= "game"
      or phase ~= "battle" or turn ~= msg.player then return end
    lanShoot(msg.player, msg.x, msg.y)
  elseif msg.type == "result" and lanRole == "guest" then
    if state ~= "game" then return end
    phase = "battle"
    applyResult(msg.shooter, msg.x, msg.y, msg.result, msg.ship,
      msg.cells, msg.winner ~= 0, msg.next)
  elseif msg.type == "next" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    readySet[msg.player] = true
    setMessage("El rival quiere revancha")
    checkReady()
  elseif msg.type == "resign" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    applyResign(msg.player, "remote")
  end
end
local function lanPoll(dt)
  if lanRole == "host" and lanServer then
    lanAnnounceTimer = lanAnnounceTimer - dt
    if lanAnnounceTimer <= 0 and lanUdp and lanMyIp then
      lanAnnounceTimer = 1
      local packet = lan.encodeAnnounce(lanMyIp, lan.TCP_PORT,
        lanClient and 2 or 1)
      lanUdp:sendto(packet, "255.255.255.255", lan.UDP_PORT)
      lanUdp:sendto(packet, lan.broadcastOf(lanMyIp), lan.UDP_PORT)
    end
    local conn = lanServer:accept()
    if conn then
      conn:settimeout(0)
      if lanClient then
        pcall(function() conn:close() end)
      else
        lanClient = { conn = conn, buf = "", seat = 2 }
        print("[barcos] LAN guest conectado")
        lanSendLobby()
        lanStatus = "Rival conectado. Pulsa A para empezar"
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
          found.seen, found.players = love.timer.getTime(), ann.players
        else
          lanDiscovered[#lanDiscovered + 1] = { ip = ann.ip,
            port = ann.port, players = ann.players,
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
  local function drain(conn, buf, fromSeat, onClose)
    for _ = 1, 32 do
      local data, err, partial = conn:receive(1024)
      local chunk = data or partial
      if chunk and #chunk > 0 then
        buf = buf .. chunk
        while true do
          local nl = buf:find("\n", 1, true)
          if not nl then break end
          local line = buf:sub(1, nl - 1)
          buf = buf:sub(nl + 1)
          local msg = lan.decodeLine(line)
          if msg and msg.type ~= "hello" then lanHandle(msg, fromSeat) end
        end
      end
      if err == "closed" then onClose(); return buf, false end
      if not data then break end
    end
    return buf, true
  end
  if lanRole == "guest" and lanConn then
    local alive
    lanBuf, alive = drain(lanConn, lanBuf, nil, function()
      if state == "game" or state == "pause" then
        setMessage("El anfitrión se ha desconectado")
        state, winner = "over", nil
      elseif state == "lanwait" then
        lanStatus = "Conexión cerrada por el anfitrión"
      end
      lanConn = nil
    end)
  end
  if lanRole == "host" and lanClient then
    local client = lanClient
    local alive
    client.buf, alive = drain(client.conn, client.buf, 2, function()
      lanClient = nil
      if state == "lanwait" then
        lanStatus = "El rival se fue. Esperando…"
      elseif state == "game" or state == "pause" then
        applyResign(2, "remote")
      end
    end)
  end
end

-- Entrada ------------------------------------------------------------------
local function myPlaceTurn()
  if state ~= "game" or phase ~= "place" then return false end
  if mode == "lan" then return placer == lanMySeat end
  return types[placer] == "human"
end
local function myShootTurn()
  if state ~= "game" or phase ~= "battle" then return false end
  if types[turn] ~= "human" then return false end
  if mode == "lan" then return turn == lanMySeat end
  return true
end
local function currentShipDef()
  return engine.SHIPS[shipIdx]
end
local function tryPlace()
  local def = currentShipDef()
  if not def then return end
  if engine.place(fleets[placer], shipIdx, cursor.x, cursor.y, horiz) then
    play("place")
    local ox, oy = 92, 108
    spawnParticles(ox + (cursor.x - 0.5) * 32,
      oy + (cursor.y - 0.5) * 32, "splash")
    shipIdx = shipIdx + 1
    if shipIdx > #engine.SHIPS then
      placementDone(placer)
    else
      setMessage("Coloca el " .. currentShipDef().name:lower()
        .. " (" .. currentShipDef().len .. ")")
    end
  else
    play("error")
    setMessage("Ahí no cabe: sin tocar otros barcos")
  end
end
local function randomPlace()
  fleets[placer] = engine.randomFleet(nil, fleets[placer])
  shipIdx = #engine.SHIPS + 1
  play("place")
  placementDone(placer)
end
local function undoPlace()
  if shipIdx <= 1 then play("error"); return end
  shipIdx = shipIdx - 1
  fleets[placer][shipIdx] = nil
  play("click", 0.8)
  setMessage("Coloca el " .. currentShipDef().name:lower())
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
  elseif state == "over" then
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
    if engine.fleetComplete(fleets[placer])
      and engine.fleetComplete(fleets[other(placer)]) then
      phase = "battle"
      cursor = cursors[turn]
      setMessage("Dispara, " .. playerName(turn))
    else
      phase = "place"
      setMessage(playerName(placer) .. ": coloca tu flota")
    end
    play("click")
  elseif myPlaceTurn() then tryPlace()
  elseif myShootTurn() then
    cursors[turn] = { x = cursor.x, y = cursor.y }
    if mode == "lan" then lanShoot(turn, cursor.x, cursor.y)
    else localShoot(turn, cursor.x, cursor.y) end
  end
end
local function pressB()
  if state == "pause" then state = "game"; play("click")
  elseif state == "over" then
    if mode == "lan" then lanClose() end
    mode = "local"; state = "menu"; buildMenu()
  elseif state == "lanwait" or state == "lanjoin" then
    lanClose(); mode = "local"; state = "menu"; buildMenu()
  elseif state == "ipedit" then lanJoinScreen(true)
  elseif myPlaceTurn() and shipIdx > 1 then undoPlace()
  elseif state == "game" then state = "pause"; play("click") end
end
local function pressX()
  if state == "pause" then
    if mode == "lan" and lanMySeat then
      applyResign(lanMySeat, "local")
      if state == "pause" then state = "game" end
    elseif mode == "local" then
      startMatch(types, starter)
    end
  elseif myPlaceTurn() then
    horiz = not horiz
    play("rotate")
  end
end
local function pressY()
  if myPlaceTurn() then randomPlace() end
end
local function pressL1()
  if state == "menu" then menuAdjust(-1); return end
  if state == "lanwait" and lanRole == "host" then
    opts.repeatHit = not opts.repeatHit
    saveSettings(); lanSendLobby(); play("click"); return
  end
  if mode == "local" and myShootTurn() then
    local remaining = engine.remainingLengths(fleets[other(turn)])
    local x, y = engine.chooseShot("dificil", shotsBy[turn], remaining)
    if x then
      hintCell = { x = x, y = y }
      hintTimer = 3.5
      setMessage("Pista del almirante: " .. engine.coord(x, y))
      play("click", 1.3)
    end
  end
end
local function pressR1()
  if state == "menu" then menuAdjust(1); return end
  if state == "lanwait" and lanRole == "host" then
    opts.repeatHit = not opts.repeatHit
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
  if state == "game" and (myPlaceTurn() or myShootTurn()) then
    local nx = math.max(1, math.min(10, cursor.x + df))
    local ny = math.max(1, math.min(10, cursor.y + dr))
    if nx ~= cursor.x or ny ~= cursor.y then
      cursor.x, cursor.y = nx, ny
      play("click", 1.5)
    end
  end
end

function love.load()
  math.randomseed(os.time())
  fonts = {
    tiny = love.graphics.newFont(11),
    small = love.graphics.newFont(14),
    normal = love.graphics.newFont(18),
    big = love.graphics.newFont(30),
    huge = love.graphics.newFont(44),
  }
  sounds = {
    click = makeTone(660, 0.07, 0.32),
    error = makeTone(170, 0.18, 0.4),
    place = makeTone(140, 0.22, 0.55, -60),
    rotate = makeTone(420, 0.12, 0.3, 500),
    launch = makeNoise(0.35, 0.5, 0.08),
    splash = makeSplash(),
    boom = makeNoise(0.7, 0.95, 0.045),
    sunk = makeTone(320, 0.9, 0.5, -260),
    horn = makeTone(196, 0.55, 0.5),
    win = makeTone(784, 0.6, 0.45, 500),
  }
  loadSettings()
  buildMenu()
  print("[barcos] listo 640x480")
end

function love.joystickpressed(joystick, button)
  local pad = love.joystick.getJoysticks()[1]
  if pad and pad:isDown(BTN.SELECT) and button == BTN.START then
    love.event.quit(); return
  end
  if button == BTN.A then pressA()
  elseif button == BTN.B then pressB()
  elseif button == BTN.X then pressX()
  elseif button == BTN.Y then pressY()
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
  elseif key == "y" then pressY()
  elseif key == "l" then pressL1()
  elseif key == "r" then pressR1() end
end

function love.update(dt)
  dt = dt * SPEED
  timeNow = timeNow + dt
  bannerT = bannerT + dt
  if hintTimer > 0 then
    hintTimer = hintTimer - dt
    if hintTimer <= 0 then hintCell = nil end
  end
  lanPoll(dt)
  if aiTimer then
    aiTimer = aiTimer - dt
    if aiTimer <= 0 then aiTimer = nil; aiAct() end
  end
  -- Animación del disparo: vuelo, impacto y pausa de lectura.
  if anim then
    anim.t = anim.t + dt
    local impactAt = anim.dur * 0.45
    if not anim.impacted and anim.t >= impactAt then
      anim.impacted = true
      local cx, cy = cellCenter(viewSeat(), anim.shooter, anim.x, anim.y)
      if anim.result == "miss" then
        play("splash")
        spawnParticles(cx, cy, "splash")
      elseif anim.result == "hit" then
        play("boom")
        spawnParticles(cx, cy, "boom")
        spawnParticles(cx, cy - 6, "smoke")
      else
        play("boom")
        play("sunk", 0.9)
        spawnParticles(cx, cy, "boom")
        spawnParticles(cx, cy, "bubbles")
        spawnParticles(cx, cy - 8, "smoke")
      end
    end
    if anim.t >= anim.dur then finishAnim() end
  end
  for i = #particles, 1, -1 do
    local p = particles[i]
    p.t = p.t + dt
    p.vy = p.vy + p.grav * dt
    p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
    if p.t >= p.life then table.remove(particles, i) end
  end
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
local function ink()
  return opts.theme == "papel" and { 0.16, 0.22, 0.34 }
    or { 0.97, 0.96, 0.92 }
end
local function text(str, x, y, font, color, align, width)
  love.graphics.setFont(font or fonts.normal)
  love.graphics.setColor(color or ink())
  if align then love.graphics.printf(str, x, y, width or 200, align)
  else love.graphics.print(str, x, y) end
end
local function drawSeaBackground()
  local th = theme()
  for i = 0, 23 do
    local f = i / 23
    love.graphics.setColor(
      th.sea[1] + (th.sea2[1] - th.sea[1]) * f,
      th.sea[2] + (th.sea2[2] - th.sea[2]) * f,
      th.sea[3] + (th.sea2[3] - th.sea[3]) * f)
    love.graphics.rectangle("fill", 0, i * 20, W, 21)
  end
  -- Oleaje suave que se mueve.
  love.graphics.setColor(th.foam[1], th.foam[2], th.foam[3], 0.16)
  love.graphics.setLineWidth(2)
  for row = 0, 7 do
    for col = 0, 5 do
      local seed = row * 17 + col * 29
      local x = (col * 118 + (seed * 37) % 60
        + math.sin(timeNow * 0.7 + seed) * 9) % (W + 60) - 30
      local y = 36 + row * 58 + (seed * 13) % 22
      love.graphics.arc("line", "open", x, y, 15,
        math.pi * 1.08, math.pi * 1.72)
      love.graphics.arc("line", "open", x + 22, y + 5, 11,
        math.pi * 1.08, math.pi * 1.72)
    end
  end
end
local function drawShipShape(ox, oy, cs, ship, ghostOk, sinkOffset)
  local st = shipStyle()
  local cells = engine.cellsFor(ship.x, ship.y, ship.len, ship.horiz)
  local x1 = ox + (cells[1].x - 1) * cs
  local y1 = oy + (cells[1].y - 1) * cs + (sinkOffset or 0)
  local w = ship.horiz and ship.len * cs or cs
  local h = ship.horiz and cs or ship.len * cs
  local pad = cs * 0.14
  local sunk = ship.hits and ship.hits >= ship.len
  love.graphics.setColor(0, 0, 0, 0.28)
  love.graphics.rectangle("fill", x1 + pad + 2, y1 + pad + 3,
    w - pad * 2, h - pad * 2, cs * 0.32, cs * 0.32)
  local hull = st.hull
  if ghostOk == true then hull = { 0.30, 0.78, 0.42 }
  elseif ghostOk == false then hull = { 0.85, 0.30, 0.25 }
  elseif sunk then hull = { 0.28, 0.26, 0.28 } end
  love.graphics.setColor(hull)
  love.graphics.rectangle("fill", x1 + pad, y1 + pad,
    w - pad * 2, h - pad * 2, cs * 0.34, cs * 0.34)
  -- Proa en el extremo final.
  love.graphics.polygon("fill",
    ship.horiz and x1 + w - pad or x1 + cs / 2,
    ship.horiz and y1 + pad or y1 + h - pad,
    ship.horiz and x1 + w - pad or x1 + pad,
    ship.horiz and y1 + h - pad or y1 + h - pad,
    ship.horiz and x1 + w - cs * 0.02 or x1 + cs / 2,
    ship.horiz and y1 + cs / 2 or y1 + h - cs * 0.02)
  -- Cubierta y torretas.
  love.graphics.setColor(ghostOk ~= nil and hull or st.deck)
  if ship.horiz then
    love.graphics.rectangle("fill", x1 + cs * 0.22, y1 + cs * 0.34,
      w - cs * 0.62, cs * 0.32, 4, 4)
  else
    love.graphics.rectangle("fill", x1 + cs * 0.34, y1 + cs * 0.22,
      cs * 0.32, h - cs * 0.62, 4, 4)
  end
  love.graphics.setColor(st.accent)
  for i, c in ipairs(cells) do
    if i == 1 or i == ship.len then
      love.graphics.circle("fill", ox + (c.x - 0.5) * cs,
        oy + (c.y - 0.5) * cs + (sinkOffset or 0), cs * 0.15)
    end
  end
  if ship.len >= 4 then
    local mid = cells[math.ceil(ship.len / 2)]
    love.graphics.setColor(0.92, 0.92, 0.90)
    love.graphics.rectangle("fill", ox + (mid.x - 0.68) * cs,
      oy + (mid.y - 0.68) * cs + (sinkOffset or 0),
      cs * 0.36, cs * 0.36, 3, 3)
  end
end
local function drawMarker(cx, cy, cs, kind)
  if kind == "miss" then
    love.graphics.setColor(0.92, 0.97, 1.0, 0.9)
    love.graphics.setLineWidth(2)
    love.graphics.circle("line", cx, cy, cs * 0.26)
    love.graphics.circle("fill", cx, cy, 2)
    love.graphics.arc("line", "open", cx, cy + cs * 0.18, cs * 0.36,
      math.pi * 1.1, math.pi * 1.9)
  elseif kind == "hit" or kind == "sunk" then
    local flick = 0.85 + 0.15 * math.sin(timeNow * 11 + cx)
    love.graphics.setColor(1.0, 0.45 * flick, 0.12, 0.95)
    love.graphics.circle("fill", cx, cy, cs * 0.30)
    love.graphics.setColor(1.0, 0.82, 0.30)
    love.graphics.circle("fill", cx, cy - 2, cs * 0.17)
    love.graphics.setColor(0.55, 0.08, 0.05)
    love.graphics.setLineWidth(3)
    local r = cs * 0.30
    love.graphics.line(cx - r, cy - r, cx + r, cy + r)
    love.graphics.line(cx + r, cy - r, cx - r, cy + r)
  end
end
local function drawBoard(ox, oy, cs, fleet, shots, showShips, title,
    radar)
  local th = theme()
  love.graphics.setColor(0, 0, 0, 0.35)
  love.graphics.rectangle("fill", ox - 16, oy - 34,
    cs * 10 + 26, cs * 10 + 46, 12, 12)
  love.graphics.setColor(th.frame)
  love.graphics.rectangle("fill", ox - 18, oy - 36,
    cs * 10 + 26, cs * 10 + 46, 12, 12)
  text(title, ox - 8, oy - 31, fonts.small, { 0.97, 0.95, 0.88 })
  -- Coordenadas A-J / 1-10.
  for i = 1, 10 do
    text(string.char(64 + i), ox + (i - 1) * cs, oy - 15,
      fonts.tiny, th.foam, "center", cs)
    text(tostring(i), ox - 16, oy + (i - 1) * cs + cs / 2 - 6,
      fonts.tiny, th.foam, "center", 14)
  end
  for y = 1, 10 do for x = 1, 10 do
    local cx, cy = ox + (x - 1) * cs, oy + (y - 1) * cs
    if (x + y) % 2 == 0 then
      love.graphics.setColor(th.sea)
    else
      love.graphics.setColor(th.sea2)
    end
    love.graphics.rectangle("fill", cx, cy, cs, cs)
  end end
  if radar then
    local cx, cy = ox + cs * 5, oy + cs * 5
    local a = timeNow * 0.9
    love.graphics.setColor(0.45, 1.0, 0.62, 0.10)
    love.graphics.arc("fill", cx, cy, cs * 5, a - 0.55, a)
    love.graphics.setColor(0.45, 1.0, 0.62, 0.45)
    love.graphics.setLineWidth(2)
    love.graphics.line(cx, cy, cx + math.cos(a) * cs * 5,
      cy + math.sin(a) * cs * 5)
  end
  love.graphics.setColor(th.grid[1], th.grid[2], th.grid[3], 0.55)
  love.graphics.setLineWidth(1)
  for i = 0, 10 do
    love.graphics.line(ox + i * cs, oy, ox + i * cs, oy + cs * 10)
    love.graphics.line(ox, oy + i * cs, ox + cs * 10, oy + i * cs)
  end
  if showShips and fleet then
    for _, s in ipairs(fleet) do
      if s then
        local sink = 0
        if anim and anim.result == "sunk" and anim.impacted
          and s.hits >= s.len then
          sink = math.min(5, (anim.t - anim.dur * 0.45) * 8)
        end
        drawShipShape(ox, oy, cs, s, nil, sink)
      end
    end
  elseif fleet then
    -- Solo se revelan los hundidos del rival.
    for _, s in ipairs(fleet) do
      if s and s.hits >= s.len then drawShipShape(ox, oy, cs, s) end
    end
  end
  if shots then
    for k, v in pairs(shots) do
      local x, y = k:match("^(%d+),(%d+)$")
      x, y = tonumber(x), tonumber(y)
      local reveal = not anim or anim.impacted
        or not (anim.x == x and anim.y == y)
      if reveal then
        drawMarker(ox + (x - 0.5) * cs, oy + (y - 0.5) * cs, cs, v)
      end
    end
  end
end
local function drawCursor(ox, oy, cs, x, y, color)
  local cx, cy = ox + (x - 0.5) * cs, oy + (y - 0.5) * cs
  local pulse = 1 + 0.08 * math.sin(timeNow * 7)
  love.graphics.setColor(color or { 1.0, 0.88, 0.35 })
  love.graphics.setLineWidth(3)
  love.graphics.rectangle("line", ox + (x - 1) * cs + 2,
    oy + (y - 1) * cs + 2, cs - 4, cs - 4, 5, 5)
  love.graphics.circle("line", cx, cy, cs * 0.34 * pulse)
  love.graphics.line(cx - cs * 0.48, cy, cx - cs * 0.20, cy)
  love.graphics.line(cx + cs * 0.20, cy, cx + cs * 0.48, cy)
  love.graphics.line(cx, cy - cs * 0.48, cx, cy - cs * 0.20)
  love.graphics.line(cx, cy + cs * 0.20, cx, cy + cs * 0.48)
end
local function drawPips(x, y, len, hits, sunk)
  for j = 1, len do
    if sunk or j <= hits then
      love.graphics.setColor(0.92, 0.38, 0.28)
    else
      love.graphics.setColor(0.62, 0.90, 0.68)
    end
    love.graphics.rectangle("fill", x + (j - 1) * 9, y, 7, 5, 2, 2)
  end
end
local SHORT = { "Porta", "Acoraz", "Crucero", "Submar", "Patrulla" }
local function drawFleetStatus(x, y, seat, label, knownSunk)
  text(label, x, y, fonts.small, { 0.97, 0.95, 0.88 })
  for i, def in ipairs(engine.SHIPS) do
    local s = fleets[seat] and fleets[seat][i]
    local sunk = knownSunk and knownSunk[i]
      or (not knownSunk and s and s.hits >= def.len) or false
    local bx = x + (i - 1) * 52
    love.graphics.setColor(0, 0, 0, 0.35)
    love.graphics.rectangle("fill", bx - 2, y + 19, 50, 30, 6, 6)
    text(SHORT[i], bx, y + 20, fonts.tiny,
      sunk and { 0.95, 0.65, 0.60 } or { 0.92, 0.94, 0.90 })
    drawPips(bx, y + 38, def.len,
      knownSunk and (sunk and def.len or 0) or (s and s.hits or 0), sunk)
  end
end
local function drawBanner()
  local slide = math.min(1, bannerT / 0.25)
  local y = 44 - (1 - slide) * 18
  love.graphics.setColor(0, 0, 0, 0.55)
  love.graphics.rectangle("fill", 90, y, 460, 34, 12, 12)
  love.graphics.setColor(1.0, 0.88, 0.35, 0.85)
  love.graphics.setLineWidth(2)
  love.graphics.rectangle("line", 90, y, 460, 34, 12, 12)
  text(message, 100, y + 7, fonts.normal, { 0.99, 0.97, 0.90 },
    "center", 440)
end
local function drawParticles()
  for _, p in ipairs(particles) do
    local a = 1 - p.t / p.life
    love.graphics.setColor(p.col[1], p.col[2], p.col[3], a * 0.9)
    if p.kind == "smoke" then
      love.graphics.circle("fill", p.x, p.y, p.r * (1 + p.t))
    elseif p.kind == "confetti" then
      love.graphics.rectangle("fill", p.x, p.y, 6, 3)
    else
      love.graphics.circle("fill", p.x, p.y, p.r)
    end
  end
end
local function drawProjectile()
  if not anim or anim.impacted then return end
  local view = viewSeat()
  local tx, ty = cellCenter(view, anim.shooter, anim.x, anim.y)
  local sx = anim.shooter == view and 92 or 548
  local sy = 438
  local f = math.min(1, anim.t / (anim.dur * 0.45))
  for i = 0, 7 do
    local ff = math.max(0, f - i * 0.035)
    local x = sx + (tx - sx) * ff
    local y = sy + (ty - sy) * ff - math.sin(ff * math.pi) * 130
    love.graphics.setColor(1.0, 0.75 - i * 0.06, 0.30, 0.75 - i * 0.09)
    love.graphics.circle("fill", x, y, 5 - i * 0.45)
  end
  local x = sx + (tx - sx) * f
  local y = sy + (ty - sy) * f - math.sin(f * math.pi) * 130
  love.graphics.setColor(0.18, 0.18, 0.20)
  love.graphics.circle("fill", x, y, 6)
  love.graphics.setColor(1.0, 0.88, 0.40)
  love.graphics.circle("fill", x - 2, y - 2, 2.4)
  -- Diana sobre la casilla.
  local ox, oy, cs = boardOrigin(anim.shooter == view and "enemy" or "own")
  drawCursor(ox, oy, cs, anim.x, anim.y, { 1.0, 0.45, 0.30 })
end

local function drawPlacement()
  local ox, oy, cs = 92, 108, 32
  drawBoard(ox, oy, cs, fleets[placer], nil, true,
    "Tu flota · " .. playerName(placer), false)
  local def = currentShipDef()
  if def and myPlaceTurn() then
    local bob = math.sin(timeNow * 4) * 1.5
    local ghost = { x = cursor.x, y = cursor.y, len = def.len,
      horiz = horiz, hits = 0 }
    local ok = engine.canPlace(fleets[placer], cursor.x, cursor.y,
      def.len, horiz)
    drawShipShape(ox, oy + bob, cs, ghost, ok)
    drawCursor(ox, oy, cs, cursor.x, cursor.y,
      ok and { 0.55, 1.0, 0.62 } or { 1.0, 0.45, 0.35 })
  end
  -- Lista de flota a la derecha.
  local x, y = 462, 116
  love.graphics.setColor(0, 0, 0, 0.45)
  love.graphics.rectangle("fill", x - 12, y - 14, 168, 238, 12, 12)
  text("Flota", x, y - 8, fonts.normal, { 0.99, 0.95, 0.85 })
  y = y + 28
  for i, d in ipairs(engine.SHIPS) do
    local placed = fleets[placer][i] ~= nil
    local current = i == shipIdx
    if current then
      love.graphics.setColor(1.0, 0.88, 0.35, 0.30)
      love.graphics.rectangle("fill", x - 6, y - 3, 156, 30, 7, 7)
    end
    love.graphics.setColor(placed and { 0.55, 0.95, 0.62 }
      or current and { 1.0, 0.88, 0.35 } or { 0.75, 0.80, 0.86 })
    love.graphics.circle("fill", x + 7, y + 10, 6)
    text(d.name, x + 20, y, fonts.small, { 0.97, 0.96, 0.92 })
    if placed then
      love.graphics.setColor(0.55, 0.95, 0.62)
      love.graphics.setLineWidth(3)
      love.graphics.line(x + 132, y + 8, x + 138, y + 14)
      love.graphics.line(x + 138, y + 14, x + 148, y + 2)
    end
    drawPips(x + 20, y + 19, d.len, placed and d.len or 0, false)
    y = y + 38
  end
  text("A colocar · X girar", x, y + 4, fonts.small,
    { 0.92, 0.94, 0.90 })
  text("Y al azar · B deshacer", x, y + 24, fonts.small,
    { 0.92, 0.94, 0.90 })
  text("Sin tocarse, ni en", x, y + 48, fonts.tiny,
    { 0.78, 0.84, 0.90 })
  text("diagonal", x, y + 62, fonts.tiny, { 0.78, 0.84, 0.90 })
end

local function drawBattle()
  local view = viewSeat()
  local foe = other(view)
  local ox1, oy1, cs = boardOrigin("own")
  local ox2, oy2 = boardOrigin("enemy")
  drawBoard(ox1, oy1, cs, fleets[view], shotsBy[foe], true,
    "Tu flota", false)
  -- Flota rival: en local contra IA no se enseña; en 2P tampoco
  -- (solo hundidos), en LAN el invitado ni la tiene.
  local foeFleet = nil
  if fleets[foe] and engine.fleetComplete(fleets[foe]) then
    foeFleet = fleets[foe]
  end
  drawBoard(ox2, oy2, cs, foeFleet, shotsBy[view], false,
    "Aguas enemigas", true)
  if myShootTurn() then
    drawCursor(ox2, oy2, cs, cursor.x, cursor.y)
    text(engine.coord(cursor.x, cursor.y), ox2 + 196, oy2 - 38,
      fonts.normal, { 1.0, 0.88, 0.35 }, "center", 60)
  end
  if hintCell and hintTimer > 0 then
    local cx = ox2 + (hintCell.x - 0.5) * cs
    local cy = oy2 + (hintCell.y - 0.5) * cs
    love.graphics.setColor(0.55, 1.0, 0.62,
      0.55 + 0.35 * math.sin(timeNow * 8))
    love.graphics.setLineWidth(3)
    love.graphics.circle("line", cx, cy,
      cs * 0.42 + math.sin(timeNow * 8) * 2)
  end
  drawFleetStatus(42, 388, view, "Tu flota")
  drawFleetStatus(356, 388, foe, "Flota enemiga", sunkBy[view])
  -- Turno.
  local turnLabel = state == "over"
    and ("Gana " .. playerName(winner or turn))
    or ("Turno: " .. playerName(turn))
  love.graphics.setColor(turn == view and { 0.30, 0.75, 0.42 }
    or { 0.85, 0.40, 0.30 })
  love.graphics.circle("fill", 246, 30, 8)
  text(turnLabel, 220, 20, fonts.normal, { 0.99, 0.97, 0.92 },
    "center", 200)
end

local function drawGame()
  drawSeaBackground()
  text("HUNDIR LOS BARCOS", 14, 8, fonts.normal,
    { 0.99, 0.95, 0.85 })
  text(mode == "lan" and "LAN" or opts.mode == "ai"
    and ("IA " .. engine.LEVELS[opts.level].label) or "2 jugadores",
    500, 8, fonts.small, { 0.90, 0.93, 0.96 }, "right", 126)
  if phase == "place" or phase == "waitfleet" then
    drawPlacement()
  else
    drawBattle()
  end
  drawProjectile()
  drawParticles()
  drawBanner()
  if phase == "pass" and state == "game" then
    love.graphics.setColor(0, 0, 0, 0.82)
    love.graphics.rectangle("fill", 0, 0, W, H)
    -- Olas decorativas en la pantalla de pase.
    love.graphics.setColor(0.45, 0.75, 0.95, 0.5)
    love.graphics.setLineWidth(3)
    for i = 0, 4 do
      local y = 330 + i * 22
      for x = 60, 560, 56 do
        love.graphics.arc("line", "open",
          x + math.sin(timeNow * 2 + i) * 6, y, 18,
          math.pi * 1.08, math.pi * 1.72)
      end
    end
    text("Pasa la consola a", 120, 150, fonts.big,
      { 0.97, 0.96, 0.92 }, "center", 400)
    local who = engine.fleetComplete(fleets[placer])
      and engine.fleetComplete(fleets[other(placer)])
      and turn or placer
    text(playerName(who), 120, 196, fonts.huge,
      { 1.0, 0.88, 0.35 }, "center", 400)
    text("Sin mirar la flota rival. Pulsa A cuando estés listo",
      70, 272, fonts.normal, { 0.92, 0.94, 0.96 }, "center", 500)
  end
  if state == "over" then
    text("A revancha · B menú", 170, 444, fonts.normal,
      { 0.99, 0.97, 0.92 }, "center", 300)
  elseif state == "game" then
    local help = phase == "place"
      and "Cruceta mover · A colocar · X girar · Y al azar · Start pausa"
      or "Cruceta apuntar · A disparar · L1 pista · Start pausa"
    text(help, 70, 452, fonts.small, { 0.92, 0.94, 0.96 },
      "center", 500)
  end
  if state == "pause" then
    love.graphics.setColor(0, 0, 0, 0.74)
    love.graphics.rectangle("fill", 0, 0, W, H)
    text("Pausa", 220, 140, fonts.huge, { 0.99, 0.97, 0.92 },
      "center", 200)
    text("B / Start seguir", 170, 226, fonts.normal,
      { 0.95, 0.96, 0.94 }, "center", 300)
    text(mode == "lan" and "A salir de la partida"
      or "A guardar y salir al menú", 170, 260, fonts.normal,
      { 0.95, 0.96, 0.94 }, "center", 300)
    text(mode == "lan" and "X retirarse"
      or "X reiniciar partida", 170, 294, fonts.normal,
      { 0.95, 0.96, 0.94 }, "center", 300)
  end
end

local function drawMenu()
  drawSeaBackground()
  text("HUNDIR LOS BARCOS", 24, 12, fonts.huge,
    { 0.99, 0.95, 0.85 })
  text("Flota clásica · IA con memoria · 2 jugadores · LAN",
    26, 64, fonts.small, { 0.92, 0.94, 0.96 })
  -- Vista previa: mini tablero con barcos y explosión.
  local ox, oy, cs = 428, 104, 17
  local demo = engine.decodeFleet("1,1,h;1,3,h;6,5,v;1,7,h;8,9,h")
  local demoShots = { ["3,1"] = "hit", ["8,8"] = "miss",
    ["6,6"] = "hit", ["2,7"] = "sunk", ["3,7"] = "sunk",
    ["4,7"] = "sunk" }
  if demo then demo[4].hits = 3 end
  drawBoard(ox, oy, cs, demo, demoShots, true, "Aguas enemigas", true)
  local ex = ox + 5.5 * cs
  local ey = oy + 5.5 * cs
  spawnParticlesPreview(ex, ey)
  text("¡Tocado y hundido!", 428, 306, fonts.small,
    { 1.0, 0.88, 0.45 }, "center", 190)
  local y = 104
  for i, item in ipairs(menuItems) do
    if i == menuSel then
      love.graphics.setColor(0.16, 0.42, 0.68, 0.92)
      love.graphics.rectangle("fill", 18, y - 2, 372, 25, 7, 7)
      love.graphics.setColor(1.0, 0.88, 0.35)
      love.graphics.circle("fill", 28, y + 10, 4)
    else
      love.graphics.setColor(0, 0, 0, 0.32)
      love.graphics.rectangle("fill", 18, y - 2, 372, 25, 7, 7)
    end
    text(item.label, 40, y, fonts.small,
      i == menuSel and { 1, 1, 1 } or { 0.90, 0.93, 0.96 })
    y = y + 26
  end
  drawParticles()
  if message ~= "" then
    text(message, 24, 444, fonts.small, { 1.0, 0.90, 0.55 })
  end
  text("Cruceta elegir · L/R cambiar · A confirmar",
    300, 444, fonts.small, { 0.85, 0.90, 0.94 })
end
function spawnParticlesPreview(x, y)
  -- Explosión fija de la vista previa (sin acumular partículas).
  local flick = 0.9 + 0.1 * math.sin(timeNow * 9)
  love.graphics.setColor(1.0, 0.50, 0.15, 0.9)
  love.graphics.circle("fill", x, y, 13 * flick)
  love.graphics.setColor(1.0, 0.85, 0.35)
  love.graphics.circle("fill", x, y - 3, 7 * flick)
  love.graphics.setColor(0.4, 0.4, 0.42, 0.55)
  love.graphics.circle("fill", x + 8, y - 16 - math.sin(timeNow * 2) * 2, 7)
  love.graphics.circle("fill", x - 6, y - 24 - math.cos(timeNow * 2) * 2, 5)
end

local function drawLan()
  drawSeaBackground()
  text(state == "lanwait" and "LAN: hundir los barcos"
    or state == "ipedit" and "LAN: IP del anfitrión"
    or "LAN: unirse", 24, 18, fonts.big, { 0.99, 0.96, 0.90 })
  if state == "lanwait" then
    if lanRole == "host" then
      text("Tu IP: " .. tostring(lanMyIp or "sin red"), 24, 84,
        fonts.normal)
      text("Rival: " .. (lanClient and "conectado" or "esperando…")
        .. " · Tocado repite: " .. (opts.repeatHit and "sí" or "no"),
        24, 122, fonts.normal)
      text("L/R tocado repite · A empezar · B cancelar",
        24, 160, fonts.normal)
    else
      text(lanStatus, 24, 84, fonts.normal)
      text("Tocado repite: " .. (lanLobby.repeatHit and "sí" or "no"),
        24, 122, fonts.normal)
      text("B salir", 24, 160, fonts.normal)
    end
    if lanStatus ~= "" and lanRole == "host" then
      text(lanStatus, 24, 204, fonts.small, { 1.0, 0.90, 0.55 })
    end
  elseif state == "ipedit" then
    text("Cruceta: elegir y cambiar · A guardar · B volver", 24, 84,
      fonts.normal)
    for i = 1, 4 do
      local x = 120 + (i - 1) * 110
      if i == ipSel then
        love.graphics.setColor(0.16, 0.42, 0.68, 0.92)
        love.graphics.rectangle("fill", x - 8, 150, 92, 54, 8, 8)
      end
      text(tostring(ipOctets[i]), x, 162, fonts.big,
        { 0.99, 0.97, 0.92 }, "center", 76)
      if i < 4 then text(".", x + 82, 162, fonts.big) end
    end
  else
    text("Partidas encontradas en tu Wi-Fi:", 24, 84, fonts.normal)
    local y = 122
    local rows = {}
    for _, d in ipairs(lanDiscovered) do
      rows[#rows + 1] = d.ip .. " · rival esperando"
    end
    rows[#rows + 1] = "Conectar a " .. opts.joinIp .. " (guardada)"
    rows[#rows + 1] = "Escribir IP a mano…"
    for i, row in ipairs(rows) do
      if i == savedSel then
        love.graphics.setColor(0.16, 0.42, 0.68, 0.92)
        love.graphics.rectangle("fill", 18, y - 3, 520, 28, 7, 7)
      end
      text(row, 26, y, fonts.normal, { 0.97, 0.96, 0.93 })
      y = y + 34
    end
    if lanStatus ~= "" then
      text(lanStatus, 24, y + 12, fonts.small, { 1.0, 0.90, 0.55 })
    end
    text("A conectar · B volver", 24, 444, fonts.small,
      { 0.85, 0.90, 0.94 })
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
  local placed, shotCounts = { 0, 0 }, { 0, 0 }
  for seat = 1, 2 do
    for i = 1, 5 do
      if fleets[seat][i] then placed[seat] = placed[seat] + 1 end
    end
    for _ in pairs(shotsBy[seat]) do
      shotCounts[seat] = shotCounts[seat] + 1
    end
  end
  return {
    state = state, phase = phase, menuLabels = labels,
    menuSel = menuSel, menuCount = #menuItems,
    modeOpt = opts.mode, level = opts.level, theme = opts.theme,
    shipStyle = opts.shipStyle, repeatHit = opts.repeatHit,
    turn = turn, placer = placer, shipIdx = shipIdx,
    cursorX = cursor.x, cursorY = cursor.y, message = message,
    placed = placed, shotCounts = shotCounts,
    shots1 = engine.encodeShots(shotsBy[1]),
    shots2 = engine.encodeShots(shotsBy[2]),
    winner = winner or 0, lanSeat = lanMySeat or 0,
    lanPlayers = lanClient and 2 or 1, lanStatus = lanStatus,
    hint = hintCell and engine.coord(hintCell.x, hintCell.y) or "",
  }
end
