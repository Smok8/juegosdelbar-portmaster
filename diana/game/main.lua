-- Diana electrónica para PortMaster (v1, Smok). Juego propio en
-- LÖVE, español 640x480, estilo Juegos del bar, sin assets
-- externos. Modos de máquina: 301, 501, Cricket, Count Up,
-- Shanghai y Reloj. Mecánica con analógicos: stick izquierdo
-- apunta con pulso de mano, stick derecho gesto de lanzamiento
-- o A manteniendo potencia. 1-4 misma consola humano/IA y LAN
-- hasta 4. Controles raw H700 una sola fuente:
-- A=4 B=5 Y=6 X=7 L1=8 R1=9 Select=10 Start=11.
if jit then jit.off() end
local E = require("engine")
local LAN = require("lan")
local W, H = 640, 480
local BTN = { A=4, B=5, Y=6, X=7, L1=8, R1=9, SELECT=10, START=11 }
local FAST = os.getenv("DIANA_FAST") and 6 or 1
local BCX, BCY, BR = 238, 252, 188
local MODES = {
  { id="301", label="301" }, { id="501", label="501" },
  { id="cricket", label="Cricket" }, { id="countup", label="Count Up" },
  { id="shanghai", label="Shanghai" }, { id="reloj", label="Reloj" },
}
local THEMES = {
  { id="bar", label="Bar de barrio", bg={0.13,0.16,0.22},
    panel={0.18,0.22,0.30}, wall={0.20,0.24,0.34} },
  { id="maquina", label="Máquina LED", bg={0.05,0.06,0.12},
    panel={0.10,0.12,0.22}, wall={0.08,0.10,0.20} },
  { id="pub", label="Pub inglés", bg={0.16,0.11,0.08},
    panel={0.24,0.17,0.12}, wall={0.28,0.19,0.13} },
  { id="neon", label="Neón", bg={0.08,0.05,0.16},
    panel={0.14,0.09,0.26}, wall={0.16,0.08,0.30} },
}
local PCOLORS = { {0.92,0.30,0.28}, {0.25,0.55,0.95},
  {0.30,0.80,0.40}, {0.95,0.75,0.25} }
local fonts, sounds
local state = "menu" -- menu|game|pause|over|stats|lanwait|lanjoin|ipedit
local opts = { seats={"human","ai","off","off"}, mode="501",
  level="medio", doubleOut=true, theme="bar", sound=true,
  lanAi=0, joinIp="192.168.1.100" }
local game, players = nil, nil -- players: {kind,seat} espejo de game
local phase = "aim" -- aim|flight|aiturn|turnend
local aimX, aimY, aimTime = 0, -0.575, 0
local charging, power, powerDir = false, 0, 1
local flight, turnDarts, message, hint = nil, {}, "", ""
local aiTimer, aiTarget, turnEndTimer = 0, nil, 0
local menuItems, menuSel, pauseSel = {}, 1, 1
local timeNow, hatPrev, repeatTimer = 0, "c", 0
local particles, confetti, bannerT = {}, {}, 0
local statsAll = { matches=0, wins={0,0,0,0}, bestTurn=0, ton80=0 }
local gesture = { armed=false, prevY=0 }
local mode = "local" -- local|lan
local lanRole, lanServer, lanConn, lanBuf = nil, nil, nil, ""
local lanClients, lanMySeat = {}, nil
local lanUdp, lanAnnounceTimer, lanDiscovered = nil, 0, {}
local lanMyIp, lanStatus = nil, ""
local lanLobby = { players=1, ai=0, mode="501" }
local readySet, savedSel, ipOctets, ipSel = {}, 1, {}, 1
local pendingThrow = nil -- invitado LAN esperando confirmación

local function theme()
  for _, t in ipairs(THEMES) do if t.id == opts.theme then return t end end
  return THEMES[1]
end
local function modeLabel(id)
  for _, m in ipairs(MODES) do if m.id == id then return m.label end end
  return id
end
local function setColor(c, a) love.graphics.setColor(c[1], c[2], c[3], a or c[4] or 1) end
local function ink(a) return {0.96,0.95,0.92,a or 1} end
local function dim(a) return {0.72,0.74,0.78,a or 1} end

-- Sonido sintetizado, nunca tumba el juego.
local function tone(freq, dur, kind, vol, slide)
  local rate = 22050; local n = math.floor(rate * dur)
  local sd = love.sound.newSoundData(n, rate, 16, 1)
  local phase = 0
  for i = 0, n - 1 do
    local t = i / rate; local env = math.max(0, 1 - t / dur)
    local f = freq + (slide or 0) * (t / dur)
    phase = phase + 2 * math.pi * f / rate
    local v
    if kind == "noise" then v = (math.random() * 2 - 1) * env
    elseif kind == "square" then v = ((t * f) % 1 < 0.5 and 1 or -1) * env * 0.6
    else v = math.sin(phase) * env end
    sd:setSample(i, math.max(-1, math.min(1, v * (vol or 0.5))))
  end
  return love.audio.newSource(sd, "static")
end
local function buildSounds()
  sounds = {}
  local ok = pcall(function()
    sounds.select = tone(700, 0.06, "sine", 0.3)
    sounds.throw = tone(900, 0.22, "sine", 0.25, -650)
    sounds.hit = tone(140, 0.12, "noise", 0.6)
    sounds.thunk = tone(90, 0.18, "sine", 0.7, -40)
    sounds.bounce = tone(300, 0.25, "square", 0.3, -220)
    sounds.good = tone(880, 0.25, "sine", 0.5)
    sounds.bad = tone(160, 0.35, "square", 0.35)
    sounds.big = tone(1175, 0.5, "sine", 0.55, 400)
    sounds.win = tone(1047, 0.8, "sine", 0.55, 500)
    sounds.tick = tone(1000, 0.04, "square", 0.2)
  end)
  if not ok then sounds = {} end
end
local function play(name)
  if not opts.sound or not sounds or not sounds[name] then return end
  pcall(function() sounds[name]:stop(); sounds[name]:play() end)
end

-- Persistencia ajustes/marcador/partida (patrón colección).
local function saveKV(file, tbl)
  local lines = {}
  for k, v in pairs(tbl) do lines[#lines+1] = k .. "=" .. tostring(v) end
  pcall(love.filesystem.write, file, table.concat(lines, "\n") .. "\n")
end
local function loadKV(file)
  local out = {}; local data = love.filesystem.read(file)
  if not data then return out end
  for line in data:gmatch("[^\n\r]+") do
    local k, v = line:match("^([^=]+)=(.*)$")
    if k then out[k] = v end
  end
  return out
end
local function saveOpts()
  saveKV("ajustes.txt", { seats=table.concat(opts.seats, ","),
    mode=opts.mode, level=opts.level,
    doubleOut=opts.doubleOut and 1 or 0, theme=opts.theme,
    sound=opts.sound and 1 or 0, lanAi=opts.lanAi, joinIp=opts.joinIp })
end
local function loadOpts()
  local t = loadKV("ajustes.txt")
  if t.seats then
    local s = {}; for x in t.seats:gmatch("[^,]+") do s[#s+1] = x end
    if #s == 4 then opts.seats = s end
  end
  if t.mode then opts.mode = t.mode end
  if t.level then opts.level = t.level end
  if t.doubleOut then opts.doubleOut = (t.doubleOut == "1") end
  if t.theme then opts.theme = t.theme end
  if t.sound then opts.sound = (t.sound == "1") end
  if t.lanAi then opts.lanAi = tonumber(t.lanAi) or 0 end
  if t.joinIp then opts.joinIp = t.joinIp end
end
local function saveStats()
  saveKV("marcador.txt", { matches=statsAll.matches,
    wins=table.concat(statsAll.wins, ","),
    bestTurn=statsAll.bestTurn, ton80=statsAll.ton80 })
end
local function loadStats()
  local t = loadKV("marcador.txt")
  statsAll.matches = tonumber(t.matches) or 0
  if t.wins then
    local i = 0
    for x in t.wins:gmatch("[^,]+") do
      i = i + 1; statsAll.wins[i] = tonumber(x) or 0
    end
  end
  statsAll.bestTurn = tonumber(t.bestTurn) or 0
  statsAll.ton80 = tonumber(t.ton80) or 0
end

local function activePlayers()
  local n = 0
  for _, s in ipairs(opts.seats) do if s ~= "off" then n = n + 1 end end
  return n
end
local function seatLabel(s)
  return s == "human" and "Humano" or s == "ai" and "IA" or "Vacío"
end
local function playerName(i)
  local p = players and players[i]
  if not p then return "Jugador " .. i end
  return (p.kind == "ai" and "IA " or "Jugador ") .. p.seat
end
local function curIdx() return game and game.current or 1 end
local function curPlayer() return players and players[curIdx()] end
local function isMyTurn()
  if mode == "lan" then return curIdx() == lanMySeat end
  local p = curPlayer(); return p and p.kind == "human"
end


local function encVal(v)
  local t = type(v)
  if t == "number" then return "n" .. string.format("%.17g", v)
  elseif t == "string" then return "s" .. v:gsub("[%%=|;,{}\n]", function(c) return string.format("%%%02X", c:byte()) end)
  elseif t == "boolean" then return v and "b1" or "b0"
  elseif t == "table" then
    local parts = {}
    for k, val in pairs(v) do parts[#parts+1] = encVal(k) .. "=" .. encVal(val) end
    return "t{" .. table.concat(parts, ";") .. "}"
  end
  return "z"
end
local function decVal(s, i)
  local c = s:sub(i, i)
  if c == "n" then
    local j = s:find("[=;}]", i) or (#s + 1)
    return tonumber(s:sub(i + 1, j - 1)), j
  elseif c == "s" then
    local j = s:find("[=;}]", i) or (#s + 1)
    local raw = s:sub(i + 1, j - 1):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
    return raw, j
  elseif c == "b" then return s:sub(i + 1, i + 1) == "1", i + 2
  elseif c == "t" then
    local tbl, j = {}, i + 2
    if s:sub(j, j) == "}" then return tbl, j + 1 end
    while true do
      local k; k, j = decVal(s, j)
      j = j + 1 -- =
      local v; v, j = decVal(s, j)
      tbl[k] = v
      if s:sub(j, j) == "}" then return tbl, j + 1 end
      j = j + 1 -- ;
    end
  end
  return nil, i + 1
end

-- Guardar/continuar partida local (estado del motor serializable).
local function saveGame()
  if mode == "lan" or not game or game.winner then
    if mode ~= "lan" then love.filesystem.remove("partida.txt") end
    return
  end
  local ok, data = pcall(encVal, game)
  if ok and data then
    saveKV("partida.txt", { mode=opts.mode, level=opts.level,
      doubleOut=opts.doubleOut and 1 or 0, data=data })
  end
end
local function hasSave() return love.filesystem.getInfo("partida.txt") ~= nil end

local function resetAim()
  aimX, aimY, aimTime = 0, -0.575, 0
  charging, power = false, 0
  gesture.armed = false
end
local function beginTurn()
  turnDarts = {}; hint = ""; resetAim()
  local p = curPlayer()
  if game.winner then return end
  if p and p.kind == "ai" and (mode == "local" or lanRole == "host") then
    phase = "aiturn"; aiTimer = 0.9 / FAST; aiTarget = nil
  else
    phase = "aim"
  end
  message = playerName(curIdx()) .. " a tirar"
  if mode == "lan" and curIdx() == lanMySeat then
    message = "Tu turno: apunta y lanza"
  end
end
local function startMatch(kinds)
  players = {}
  for i, k in ipairs(kinds) do players[i] = { kind=k, seat=i } end
  game = E.newGame(opts.mode, players, { doubleOut=opts.doubleOut })
  readySet = {}; pendingThrow = nil
  state = "game"; bannerT = 2
  beginTurn(); saveGame()
end
local function startLocal()
  if activePlayers() < 1 then
    message = "Deja al menos un asiento ocupado."; return
  end
  mode, lanMySeat = "local", nil
  local kinds = {}
  for _, s in ipairs(opts.seats) do
    if s ~= "off" then kinds[#kinds+1] = s end
  end
  startMatch(kinds)
end
local function loadGame()
  local t = loadKV("partida.txt")
  if not t.data then return false end
  opts.mode = t.mode or opts.mode
  opts.level = t.level or opts.level
  if t.doubleOut then opts.doubleOut = (t.doubleOut == "1") end
  local ok, st = pcall(decVal, t.data, 1)
  local g = ok and E.fromState(st) or nil
  if not ok or not g then return false end
  game = g; mode, lanMySeat = "local", nil
  players = {}
  for i, p in ipairs(game.players) do
    players[i] = { kind=p.kind or "human", seat=p.seat or i }
  end
  state = "game"; bannerT = 1
  beginTurn()
  message = "Partida continuada. " .. message
  return true
end

local function gauss()
  return (math.random() + math.random() + math.random() - 1.5) / 1.5
end
-- Pulso de la mano: balanceo que crece con el tiempo apuntando.
local function sway()
  local amp = 0.012 + math.min(0.05, aimTime * 0.006)
  if charging then amp = amp * 1.5 end
  local t = timeNow
  return math.sin(t * 2.1) * amp + math.sin(t * 5.3) * amp * 0.35,
         math.cos(t * 1.7) * amp + math.sin(t * 4.1) * amp * 0.35, amp
end
local function reticle()
  local sx, sy = sway()
  return aimX + sx, aimY + sy
end

local applyDartAt -- adelante
local function launchDart(x, y, bounce, fromLan)
  phase = "flight"
  flight = { x=x, y=y, t=0, dur=0.38 / FAST, bounce=bounce,
    fromLan=fromLan }
  play("throw")
end
-- Tiro humano: potencia y desviación lateral -> punto de impacto.
local function humanThrow(pw, lateral)
  local rx, ry = reticle()
  local _, _, amp = sway()
  local err = (pw - 70) / 30 -- 0 en zona verde
  local sigma = 0.010 + math.abs(err) * 0.055 + amp * 0.45
  local x = rx + gauss() * sigma * 2.2 + (lateral or 0) * 0.16
  local y = ry + gauss() * sigma * 2.2
  if err < 0 then y = y - err * 0.30 end -- flojo: cae bajo
  if err > 0 then y = y - err * 0.06 end -- pasado: tiende alto
  local bounce = false
  if pw < 24 then bounce = true -- ni llega
  elseif pw > 96 and math.random() < 0.4 then bounce = true end
  charging = false
  if mode == "lan" and lanRole == "guest" then
    -- El invitado manda el tiro y espera confirmación del anfitrión.
    pendingThrow = { x=x, y=y, bounce=bounce }
    local line = string.format("THROW player=%d dart=%d x=%.4f y=%.4f",
      lanMySeat, #turnDarts + 1, x, y)
    if lanConn then pcall(function() lanConn:send(line .. "\n") end) end
    phase = "waitlan"; message = "Dardo lanzado…"
    return
  end
  launchDart(x, y, bounce, false)
  if mode == "lan" and lanRole == "host" then
    for _, c in ipairs(lanClients) do
      pcall(function() c.conn:send(string.format(
        "DART player=%d dart=%d x=%.4f y=%.4f\n",
        lanMySeat, #turnDarts + 1, x, y)) end)
    end
  end
end
local function aiThrow()
  local tx, ty = E.aiTarget(game, curIdx())
  tx, ty = tx or 0, ty or -0.575
  -- Agrupación: la IA difícil/medio busca el primer dardo bueno.
  if #turnDarts > 0 and opts.level == "dificil" then
    local first = turnDarts[1]
    if first and not first.bounce and first.points >= 40 then
      tx, ty = first.x, first.y
    end
  end
  local sigma = ({ facil=0.24, medio=0.14, dificil=0.065 })[opts.level] or 0.09
  local x = tx + gauss() * sigma * 2.6
  local y = ty + gauss() * sigma * 2.6
  local bounce = math.random() < ({ facil=0.03, medio=0.01, dificil=0.002 })[opts.level]
  launchDart(x, y, bounce, false)
  if mode == "lan" and lanRole == "host" then
    for _, c in ipairs(lanClients) do
      pcall(function() c.conn:send(string.format(
        "DART player=%d dart=%d x=%.4f y=%.4f\n",
        curIdx(), #turnDarts + 1, x, y)) end)
    end
  end
end

local function finishMatch()
  state = "over"; phase = "aim"
  statsAll.matches = statsAll.matches + 1
  if game.winner and players[game.winner] then
    local seat = players[game.winner].seat
    statsAll.wins[seat] = (statsAll.wins[seat] or 0) + 1
  end
  saveStats(); saveGame()
  play("win")
  for _ = 1, 90 do
    confetti[#confetti+1] = { x=math.random(W), y=-math.random(200),
      vy=60 + math.random() * 120, vx=(math.random() - 0.5) * 40,
      rot=math.random() * 6.28, c=PCOLORS[math.random(4)] }
  end
end

function applyDartAt(x, y, bounce)
  local hit = bounce and { num=0, mult=0, points=0, label="¡Rebote!" }
    or E.scoreAt(x, y, 1)
  local before = curIdx()
  local ev = game:applyDart(hit) or {}
  turnDarts[#turnDarts+1] = { x=x, y=y, bounce=bounce,
    label=hit.label, points=hit.points or 0, seat=before }
  if bounce then play("bounce")
  elseif (hit.points or 0) >= 50 then play("big")
  elseif (hit.points or 0) > 0 then play("thunk")
  else play("hit") end
  for _ = 1, 10 do
    particles[#particles+1] = { x=BCX + x * BR, y=BCY + y * BR,
      vx=(math.random() - 0.5) * 120, vy=-math.random() * 90,
      life=0.4, c={0.95,0.85,0.5} }
  end
  local turnScore = 0
  for _, d in ipairs(turnDarts) do turnScore = turnScore + d.points end
  if ev.bust then
    message = "¡Pasado! El turno no cuenta."
    play("bad")
  elseif ev.shanghai then
    message = "¡SHANGHAI! " .. playerName(before) .. " gana."
  elseif hit.label then
    message = playerName(before) .. ": " .. hit.label
      .. ((hit.points or 0) > 0 and (" (" .. hit.points .. ")") or "")
  end
  if turnScore == 180 then message = "¡180! ¡CIENTO OCHENTA!"; play("big") end
  if ev.winner or game.winner then
    if turnScore > statsAll.bestTurn then statsAll.bestTurn = turnScore end
    if turnScore >= 100 then statsAll.ton80 = statsAll.ton80 + 1 end
    saveStats()
    phase = "turnend"; turnEndTimer = 1.6 / FAST
    return
  end
  if ev.turnEnded or #turnDarts >= 3 or ev.bust then
    if turnScore > statsAll.bestTurn then statsAll.bestTurn = turnScore end
    if turnScore >= 100 then statsAll.ton80 = statsAll.ton80 + 1 end
    saveStats()
    phase = "turnend"; turnEndTimer = 1.3 / FAST
  else
    resetAim()
    local p = curPlayer()
    if p and p.kind == "ai" and (mode == "local" or lanRole == "host") then
      phase = "aiturn"; aiTimer = 0.8 / FAST
    else
      phase = "aim"
    end
  end
  saveGame()
end

-- Menú ---------------------------------------------------------------------
local function buildMenu()
  menuItems = {}
  if hasSave() then
    menuItems[#menuItems+1] = { label="Continuar partida", act="continue" }
  end
  menuItems[#menuItems+1] = { label="Jugar", act="play" }
  menuItems[#menuItems+1] = { label="Modo: " .. modeLabel(opts.mode), act="mode" }
  for i = 1, 4 do
    menuItems[#menuItems+1] = { label="Asiento " .. i .. ": "
      .. seatLabel(opts.seats[i]), act="seat", seat=i }
  end
  local ll = { facil="Fácil", medio="Medio", dificil="Difícil" }
  menuItems[#menuItems+1] = { label="Nivel IA: " .. (ll[opts.level] or opts.level), act="level" }
  menuItems[#menuItems+1] = { label="Salida a doble: "
    .. (opts.doubleOut and "Sí" or "No"), act="doubleout" }
  menuItems[#menuItems+1] = { label="LAN: crear mesa (hasta 4)", act="lancreate" }
  menuItems[#menuItems+1] = { label="LAN: unirse a una mesa", act="lanjoin" }
  menuItems[#menuItems+1] = { label="IA de relleno en LAN: " .. opts.lanAi, act="lanai" }
  menuItems[#menuItems+1] = { label="Tema: " .. theme().label, act="theme" }
  menuItems[#menuItems+1] = { label="Sonido: " .. (opts.sound and "Sí" or "No"), act="sound" }
  menuItems[#menuItems+1] = { label="Estadísticas", act="stats" }
  if menuSel > #menuItems then menuSel = #menuItems end
end
local function cycle(list, cur, dir)
  local i = 1
  for j, v in ipairs(list) do if v == cur then i = j end end
  return list[(i - 1 + dir) % #list + 1]
end
local lanCreate, lanJoinScreen, lanClose
local function menuActivate(dir)
  local item = menuItems[menuSel]; if not item then return end
  local a = item.act
  if dir == 0 then
    if a == "play" then startLocal(); return
    elseif a == "continue" then loadGame(); return
    elseif a == "lancreate" then lanCreate(); return
    elseif a == "lanjoin" then lanJoinScreen(); return
    elseif a == "stats" then state = "stats"; return end
    dir = 1
  end
  if a == "mode" then
    local ids = {}; for _, m in ipairs(MODES) do ids[#ids+1] = m.id end
    opts.mode = cycle(ids, opts.mode, dir)
  elseif a == "seat" then
    opts.seats[item.seat] = cycle({ "human", "ai", "off" },
      opts.seats[item.seat], dir)
  elseif a == "level" then
    opts.level = cycle({ "facil", "medio", "dificil" }, opts.level, dir)
  elseif a == "doubleout" then opts.doubleOut = not opts.doubleOut
  elseif a == "lanai" then opts.lanAi = (opts.lanAi + dir) % 3
  elseif a == "theme" then
    local ids = {}; for _, t in ipairs(THEMES) do ids[#ids+1] = t.id end
    opts.theme = cycle(ids, opts.theme, dir)
  elseif a == "sound" then opts.sound = not opts.sound
  end
  play("select"); saveOpts(); buildMenu()
end

-- LAN ----------------------------------------------------------------------
function lanClose()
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
  lanLobby = { players=lanHumanCount(), ai=lanAiCount(), mode=opts.mode }
  local line = string.format("LOBBY players=%d ai=%d mode=%s\n",
    lanLobby.players, lanLobby.ai, lanLobby.mode)
  for _, c in ipairs(lanClients) do
    pcall(function() c.conn:send(line) end)
  end
end
local function lanBroadcast(line)
  if lanRole == "host" then
    for _, c in ipairs(lanClients) do
      pcall(function() c.conn:send(line .. "\n") end)
    end
  elseif lanConn then
    pcall(function() lanConn:send(line .. "\n") end)
  end
end
function lanCreate()
  lanClose(); mode = "lan"
  local socket = LAN.socket()
  if not socket then
    lanStatus = "Sin LuaSocket en este runtime"; state = "lanwait"; return
  end
  lanMyIp = LAN.localIp()
  local server, err = socket.bind("*", LAN.TCP_PORT)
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
  lanLobby = { players=1, ai=lanAiCount(), mode=opts.mode }
  lanStatus = "Esperando jugadores… A empieza, L1/R1 IA de relleno"
  state = "lanwait"
end
function lanJoinScreen()
  lanClose(); mode = "lan"
  local socket = LAN.socket()
  if socket then
    local udp = socket.udp()
    if udp then
      pcall(function() udp:setoption("reuseaddr", true) end)
      if udp:setsockname("*", LAN.UDP_PORT) then
        udp:settimeout(0); lanUdp = udp
      else udp:close() end
    end
  end
  lanMyIp = LAN.localIp()
  lanDiscovered = {}; savedSel = 1
  state = "lanjoin"
end
local function lanConnect(ip, port)
  local socket = LAN.socket(); if not socket then return end
  local conn = socket.connect(ip, port or LAN.TCP_PORT)
  if not conn then
    lanStatus = "Sin respuesta en " .. ip; play("bad"); return
  end
  conn:settimeout(0)
  if lanUdp then pcall(function() lanUdp:close() end); lanUdp = nil end
  lanConn, lanRole, lanBuf = conn, "guest", ""
  opts.joinIp = ip; saveOpts()
  pcall(function() lanConn:send("HELLO 1\n") end)
  lanLobby = { players=2, ai=0, mode=opts.mode }
  lanStatus = "Conectado, esperando a que el anfitrión empiece…"
  state = "lanwait"
end
local function lanStartMatch()
  if lanRole ~= "host" then return end
  local humans, ai = lanHumanCount(), lanAiCount()
  if humans + ai < 2 then
    lanStatus = "Hacen falta al menos dos (o añade IA con L1/R1)"
    play("bad"); return
  end
  local kinds, seats = {}, {}
  for i = 1, humans do kinds[i] = "human"; seats[#seats+1] = "H" end
  for i = humans + 1, humans + ai do kinds[i] = "ai"; seats[#seats+1] = "A" end
  for _, c in ipairs(lanClients) do
    pcall(function() c.conn:send(string.format(
      "START you=%d mode=%s seats=%s\n", c.seat, opts.mode,
      table.concat(seats))) end)
  end
  if lanUdp then pcall(function() lanUdp:close() end); lanUdp = nil end
  if lanServer then pcall(function() lanServer:close() end); lanServer = nil end
  startMatch(kinds)
  message = "Mesa LAN de " .. (humans + ai) .. ". " .. message
end
local function applyResign(seat)
  if players and players[seat] then
    players[seat].kind = "ai"
    if game and game.players[seat] then game.players[seat].kind = "ai" end
    message = playerName(seat) .. " se fue: la IA coge su sitio"
    if state == "game" and curIdx() == seat and phase == "aim"
      and (mode == "local" or lanRole == "host") then
      phase = "aiturn"; aiTimer = 0.8 / FAST
    end
  end
end
local function checkReady()
  if state ~= "over" or mode ~= "lan" then return end
  local humans = 0
  for i, p in ipairs(players) do
    if p.kind == "human" then
      humans = humans + 1
      if not readySet[i] then return end
    end
  end
  if humans == 0 then return end
  local kinds = {}
  for i, p in ipairs(players) do kinds[i] = p.kind end
  startMatch(kinds)
end
local function lanHandle(msg, fromSeat)
  if msg.type == "lobby" and lanRole == "guest" then
    lanLobby = { players=msg.players, ai=msg.ai, mode=msg.mode }
    opts.mode = msg.mode
    lanStatus = "En la mesa: " .. msg.players .. " humanos"
      .. (msg.ai > 0 and (" + " .. msg.ai .. " IA") or "")
      .. " · " .. modeLabel(msg.mode) .. ". Esperando al anfitrión…"
  elseif msg.type == "start" and lanRole == "guest" then
    lanMySeat = msg.you; opts.mode = msg.mode
    local kinds = {}
    for i = 1, #msg.seats do
      kinds[i] = msg.seats:sub(i, i) == "A" and "ai" or "human"
    end
    startMatch(kinds)
    message = "Mesa LAN: eres el asiento " .. msg.you .. ". " .. message
  elseif msg.type == "throw" and lanRole == "host" then
    -- Validación del anfitrión: asiento, turno y dardo que toca.
    if fromSeat ~= msg.player or not game or game.winner then return end
    if curIdx() ~= msg.player or msg.dart ~= #turnDarts + 1 then return end
    if phase ~= "aim" and phase ~= "waitlan" then return end
    lanBroadcast(string.format("DART player=%d dart=%d x=%.4f y=%.4f",
      msg.player, msg.dart, msg.x, msg.y))
    launchDart(msg.x, msg.y, false, true)
  elseif msg.type == "dart" and lanRole == "guest" then
    if not game or game.winner then return end
    if curIdx() ~= msg.player or msg.dart ~= #turnDarts + 1 then return end
    pendingThrow = nil
    launchDart(msg.x, msg.y, false, true)
  elseif msg.type == "next" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    readySet[msg.player] = true
    if lanRole == "host" then
      for _, c in ipairs(lanClients) do
        if c.seat ~= fromSeat then
          pcall(function() c.conn:send("NEXT player=" .. msg.player .. "\n") end)
        end
      end
    end
    checkReady()
  elseif msg.type == "resign" then
    if lanRole == "host" and fromSeat ~= msg.player then return end
    if lanRole == "host" then
      for _, c in ipairs(lanClients) do
        if c.seat ~= fromSeat then
          pcall(function() c.conn:send("RESIGN player=" .. msg.player .. "\n") end)
        end
      end
    end
    applyResign(msg.player)
  end
end
local function lanPoll(dt)
  if lanRole == "host" and lanServer then
    lanAnnounceTimer = lanAnnounceTimer - dt
    if lanAnnounceTimer <= 0 and lanUdp and lanMyIp then
      lanAnnounceTimer = 1
      local packet = LAN.encodeAnnounce(lanMyIp, LAN.TCP_PORT,
        opts.mode, lanHumanCount())
      lanUdp:sendto(packet, "255.255.255.255", LAN.UDP_PORT)
      lanUdp:sendto(packet, LAN.broadcastOf(lanMyIp), LAN.UDP_PORT)
    end
    local conn = lanServer:accept()
    if conn then
      conn:settimeout(0)
      if lanHumanCount() >= 4 then
        pcall(function() conn:close() end)
      else
        lanClients[#lanClients+1] = { conn=conn, buf="",
          seat=lanHumanCount() + 1 }
        lanSendLobby(); play("select")
      end
    end
  end
  if state == "lanjoin" and lanUdp then
    for _ = 1, 16 do
      local data = lanUdp:receivefrom()
      if not data then break end
      local ann = LAN.decodeAnnounce(data)
      if ann and ann.ip ~= lanMyIp then
        local found = nil
        for _, d in ipairs(lanDiscovered) do
          if d.ip == ann.ip and d.port == ann.port then found = d end
        end
        if found then
          found.seen, found.mode, found.players =
            love.timer.getTime(), ann.mode, ann.players
        else
          lanDiscovered[#lanDiscovered+1] = { ip=ann.ip, port=ann.port,
            mode=ann.mode, players=ann.players, seen=love.timer.getTime() }
          play("select")
        end
      end
    end
    local now = love.timer.getTime()
    for i = #lanDiscovered, 1, -1 do
      if now - lanDiscovered[i].seen > 4 then table.remove(lanDiscovered, i) end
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
          local msg = LAN.decodeLine(line)
          if msg then lanHandle(msg, nil) end
          if not lanConn then break end
        end
      end
      if err == "closed" then
        if state == "game" or state == "pause" or state == "over" then
          message = "El anfitrión se ha desconectado"
          state = "over"
        else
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
            local msg = LAN.decodeLine(line)
            if msg and msg.type ~= "hello" then lanHandle(msg, client.seat) end
          end
        end
        if err == "closed" then
          local seat = client.seat
          table.remove(lanClients, i)
          pcall(function() client.conn:close() end)
          if state == "lanwait" then
            for j, c in ipairs(lanClients) do c.seat = j + 1 end
            lanSendLobby()
          else
            lanBroadcast("RESIGN player=" .. seat)
            applyResign(seat)
          end
          break
        elseif not data then break end
      end
    end
  end
end

-- Entrada ------------------------------------------------------------------
local function pad()
  local pads = love.joystick.getJoysticks()
  return pads and pads[1]
end
local function axis(i)
  local p = pad(); if not p then return 0 end
  local ok, v = pcall(function() return p:getAxis(i) end)
  return ok and v or 0
end
local function backToMenu()
  if mode == "lan" then lanClose(); mode = "local" end
  state = "menu"; buildMenu()
end
local function press(action)
  if state == "menu" then
    if action == "up" then
      menuSel = menuSel > 1 and menuSel - 1 or #menuItems; play("select")
    elseif action == "down" then
      menuSel = menuSel < #menuItems and menuSel + 1 or 1; play("select")
    elseif action == "left" then menuActivate(-1)
    elseif action == "right" then menuActivate(1)
    elseif action == "a" then menuActivate(0) end
  elseif state == "stats" then
    if action == "a" or action == "b" then state = "menu"; buildMenu() end
  elseif state == "lanwait" then
    if action == "a" and lanRole == "host" then lanStartMatch()
    elseif (action == "left" or action == "right") and lanRole == "host" then
      opts.lanAi = (opts.lanAi + (action == "right" and 1 or 2)) % 3
      saveOpts(); lanSendLobby()
      lanStatus = "Mesa: " .. lanHumanCount() .. " humanos + "
        .. lanAiCount() .. " IA · A empieza"
    elseif action == "b" then backToMenu() end
  elseif state == "lanjoin" then
    local total = #lanDiscovered + 2
    if action == "up" then savedSel = savedSel > 1 and savedSel - 1 or total
    elseif action == "down" then savedSel = savedSel < total and savedSel + 1 or 1
    elseif action == "a" then
      if savedSel <= #lanDiscovered then
        local d = lanDiscovered[savedSel]; lanConnect(d.ip, d.port)
      elseif savedSel == #lanDiscovered + 1 then
        lanConnect(opts.joinIp, LAN.TCP_PORT)
      else
        ipOctets = {}
        for octet in opts.joinIp:gmatch("%d+") do
          ipOctets[#ipOctets+1] = tonumber(octet)
        end
        while #ipOctets < 4 do ipOctets[#ipOctets+1] = 0 end
        ipSel = 1; state = "ipedit"
      end
    elseif action == "b" then backToMenu() end
  elseif state == "ipedit" then
    if action == "left" then ipSel = ipSel > 1 and ipSel - 1 or 4
    elseif action == "right" then ipSel = ipSel < 4 and ipSel + 1 or 1
    elseif action == "up" then
      ipOctets[ipSel] = (ipOctets[ipSel] + 1) % 256
    elseif action == "down" then
      ipOctets[ipSel] = (ipOctets[ipSel] + 255) % 256
    elseif action == "a" then
      opts.joinIp = table.concat(ipOctets, "."); saveOpts()
      state = "lanjoin"
    elseif action == "b" then state = "lanjoin" end
  elseif state == "game" then
    if action == "start" or action == "b" then
      state = "pause"; pauseSel = 1
    elseif action == "x" and phase == "aim" and isMyTurn() then
      -- Pista de cierre / objetivo.
      if opts.mode == "301" or opts.mode == "501" then
        local p = game.players[curIdx()]
        local seq, txt = E.checkoutHint(p.remaining or p.score,
          3 - #turnDarts, opts.doubleOut)
        hint = seq and ("Cierre: " .. txt)
          or "Sin cierre con los dardos que quedan"
      elseif opts.mode == "cricket" then
        hint = "Cierra 20-15 y bull; los excesos puntúan"
      elseif opts.mode == "shanghai" then
        hint = "Esta ronda puntúa el " .. tostring(game.targetNumber)
      elseif opts.mode == "reloj" then
        local p = game.players[curIdx()]
        hint = "Te toca el " .. (p.target == 25 and "bull" or tostring(p.target))
      else
        hint = "A sumar: triple 20 es lo gordo"
      end
      play("tick")
    end
  elseif state == "pause" then
    if action == "up" then pauseSel = pauseSel > 1 and pauseSel - 1 or 3
    elseif action == "down" then pauseSel = pauseSel < 3 and pauseSel + 1 or 1
    elseif action == "a" then
      if pauseSel == 1 then state = "game"
      elseif pauseSel == 2 then
        if mode == "lan" then
          lanBroadcast("RESIGN player=" .. lanMySeat)
          applyResign(lanMySeat); backToMenu()
        else
          local kinds = {}
          for i, p in ipairs(players) do kinds[i] = p.kind end
          startMatch(kinds)
        end
      else
        if mode == "lan" then lanBroadcast("RESIGN player=" .. lanMySeat) end
        saveGame(); backToMenu()
      end
    elseif action == "b" or action == "start" then state = "game" end
  elseif state == "over" then
    if action == "a" then
      if mode == "lan" then
        readySet[lanMySeat] = true
        lanBroadcast("NEXT player=" .. lanMySeat)
        message = "Esperando a los demás para la revancha…"
        checkReady()
      else
        local kinds = {}
        for i, p in ipairs(players) do kinds[i] = p.kind end
        startMatch(kinds)
      end
    elseif action == "b" then backToMenu() end
  end
end
local btnMap = { [BTN.A]="a", [BTN.B]="b", [BTN.Y]="y", [BTN.X]="x",
  [BTN.L1]="left", [BTN.R1]="right", [BTN.START]="start" }
function love.joystickpressed(_, button)
  local p = pad()
  if p and p:isDown(BTN.SELECT) and button == BTN.START then
    saveGame(); love.event.quit(); return
  end
  if button == BTN.A and state == "game" and phase == "aim"
    and isMyTurn() then
    charging, power, powerDir = true, 0, 1
    return
  end
  local a = btnMap[button]
  if a then press(a) end
end
function love.joystickreleased(_, button)
  if button == BTN.A and charging and state == "game"
    and phase == "aim" and isMyTurn() then
    humanThrow(power, 0)
  end
end
function love.keypressed(key)
  local map = { up="up", down="down", left="left", right="right",
    ["return"]="a", escape="b", x="x", p="start" }
  if key == "space" and state == "game" and phase == "aim"
    and isMyTurn() then
    charging, power, powerDir = true, 0, 1; return
  end
  if map[key] then press(map[key]) end
end
function love.keyreleased(key)
  if key == "space" and charging and state == "game"
    and phase == "aim" and isMyTurn() then
    humanThrow(power, 0)
  end
end

function love.load()
  math.randomseed(os.time())
  fonts = {
    big = love.graphics.newFont(34), mid = love.graphics.newFont(22),
    small = love.graphics.newFont(16), tiny = love.graphics.newFont(13),
    num = love.graphics.newFont(15),
  }
  buildSounds()
  if os.getenv("DIANA_HARNESS") then
    local chunk = love.filesystem.load("harness.lua")
    if chunk then chunk() end
  end
  loadOpts(); loadStats(); buildMenu()
end

function love.update(dt)
  dt = math.min(dt, 0.05)
  timeNow = timeNow + dt
  if bannerT > 0 then bannerT = bannerT - dt end
  for i = #particles, 1, -1 do
    local q = particles[i]
    q.life = q.life - dt; q.x = q.x + q.vx * dt
    q.y = q.y + q.vy * dt; q.vy = q.vy + 500 * dt
    if q.life <= 0 then table.remove(particles, i) end
  end
  for _, q in ipairs(confetti) do
    q.y = q.y + q.vy * dt; q.x = q.x + q.vx * dt; q.rot = q.rot + dt * 3
    if q.y > H + 10 then q.y = -10 end
  end
  if mode == "lan" then lanPoll(dt) end
  -- Cruceta con repetición en menús y mira.
  local p = pad()
  local hat = p and p:getHat(1) or "c"
  if hat ~= hatPrev then
    hatPrev = hat; repeatTimer = 0.35
    if hat:find("u") then press(state == "game" and "none" or "up") end
    if hat:find("d") then press(state == "game" and "none" or "down") end
    if hat:find("l") then press(state == "game" and "none" or "left") end
    if hat:find("r") then press(state == "game" and "none" or "right") end
  elseif hat ~= "c" and state ~= "game" then
    repeatTimer = repeatTimer - dt
    if repeatTimer <= 0 then
      repeatTimer = 0.12
      if hat:find("u") then press("up") end
      if hat:find("d") then press("down") end
      if hat:find("l") then press("left") end
      if hat:find("r") then press("right") end
    end
  end
  if state ~= "game" then return end
  if phase == "aim" and isMyTurn() then
    aimTime = aimTime + dt
    local ax, ay = axis(1), axis(2)
    if math.abs(ax) < 0.18 then ax = 0 end
    if math.abs(ay) < 0.18 then ay = 0 end
    local speed = 1.15 * dt
    aimX = aimX + ax * speed; aimY = aimY + ay * speed
    if hat:find("l") then aimX = aimX - 0.55 * dt end
    if hat:find("r") then aimX = aimX + 0.55 * dt end
    if hat:find("u") then aimY = aimY - 0.55 * dt end
    if hat:find("d") then aimY = aimY + 0.55 * dt end
    aimX = math.max(-1.18, math.min(1.18, aimX))
    aimY = math.max(-1.18, math.min(1.18, aimY))
    if charging then
      power = power + powerDir * dt * 95
      if power >= 100 then power, powerDir = 100, -1 end
      if power <= 0 then power, powerDir = 0, 1 end
    end
    -- Gesto stick derecho: abajo arma, arriba suelta.
    local ry, rx = axis(4), axis(3)
    if ry > 0.55 then gesture.armed = true end
    if gesture.armed and ry < -0.30 then
      local vel = math.abs(ry - gesture.prevY) / math.max(dt, 0.001)
      local pw = math.max(15, math.min(100, 38 + vel * 7))
      gesture.armed = false
      if not charging then humanThrow(pw, rx) end
    end
    gesture.prevY = ry
  elseif phase == "aiturn" then
    aiTimer = aiTimer - dt
    if aiTimer <= 0 then aiThrow() end
  elseif phase == "flight" and flight then
    flight.t = flight.t + dt
    if flight.t >= flight.dur then
      local f = flight; flight = nil
      applyDartAt(f.x, f.y, f.bounce)
    end
  elseif phase == "turnend" then
    turnEndTimer = turnEndTimer - dt
    if turnEndTimer <= 0 then
      if game.winner or game.finished then finishMatch()
      else beginTurn() end
    end
  end
end

-- Dibujo -------------------------------------------------------------------
local function text(s, x, y, font, color, align, width)
  love.graphics.setFont(font); setColor(color or ink())
  if align then love.graphics.printf(s, x, y, width or 200, align)
  else love.graphics.print(s, x, y) end
end
local function wedge(r0, r1, i, color)
  -- Sector i (0=20 arriba), ángulos LÖVE: 0 = derecha, horario.
  local a0 = -math.pi / 2 + (i - 0.5) * (math.pi / 10)
  local a1 = a0 + math.pi / 10
  local pts = {}
  local steps = 6
  for s = 0, steps do
    local a = a0 + (a1 - a0) * s / steps
    pts[#pts+1] = BCX + math.cos(a) * BR * r1
    pts[#pts+1] = BCY + math.sin(a) * BR * r1
  end
  for s = steps, 0, -1 do
    local a = a0 + (a1 - a0) * s / steps
    pts[#pts+1] = BCX + math.cos(a) * BR * r0
    pts[#pts+1] = BCY + math.sin(a) * BR * r0
  end
  setColor(color)
  love.graphics.polygon("fill", pts)
end
local function drawBoard()
  local th = theme()
  setColor(th.wall)
  love.graphics.rectangle("fill", 18, 30, 440, 444, 18, 18)
  setColor({0.92,0.75,0.35})
  love.graphics.setLineWidth(3)
  love.graphics.rectangle("line", 18, 30, 440, 444, 18, 18)
  love.graphics.setLineWidth(1)
  setColor({0.08,0.08,0.10})
  love.graphics.circle("fill", BCX, BCY, BR + 22)
  local cream, black = {0.93,0.87,0.75}, {0.12,0.12,0.15}
  local red, green = {0.78,0.16,0.16}, {0.16,0.62,0.32}
  for i = 0, 19 do
    local single = (i % 2 == 0) and cream or black
    local ring = (i % 2 == 0) and red or green
    wedge(0.62, 0.94, i, single)
    wedge(0.16, 0.53, i, single)
    wedge(0.94, 1.00, i, ring)
    wedge(0.53, 0.62, i, ring)
  end
  setColor(green); love.graphics.circle("fill", BCX, BCY, BR * 0.16)
  setColor(red); love.graphics.circle("fill", BCX, BCY, BR * 0.07)
  setColor({0.75,0.75,0.78}, 0.8)
  for _, r in ipairs({ 1, 0.94, 0.62, 0.53, 0.16, 0.07 }) do
    love.graphics.circle("line", BCX, BCY, BR * r)
  end
  for i, n in ipairs(E.ORDER) do
    local a = -math.pi / 2 + (i - 1) * math.pi / 10
    local x, y = BCX + math.cos(a) * (BR + 13), BCY + math.sin(a) * (BR + 13)
    text(tostring(n), x - 14, y - 8, fonts.num, ink(), "center", 28)
  end
end
local function drawDart(x, y, color, scale, alpha)
  local px, py = BCX + x * BR, BCY + y * BR
  local s = scale or 1
  setColor({0,0,0}, 0.35 * (alpha or 1))
  love.graphics.ellipse("fill", px + 4, py + 6, 10 * s, 4 * s)
  setColor({0.85,0.87,0.90}, alpha)
  love.graphics.setLineWidth(3 * s)
  love.graphics.line(px, py, px + 34 * s, py + 26 * s)
  love.graphics.setLineWidth(1)
  setColor(color, alpha)
  love.graphics.polygon("fill", px + 34 * s, py + 26 * s,
    px + 52 * s, py + 20 * s, px + 44 * s, py + 36 * s)
  love.graphics.polygon("fill", px + 34 * s, py + 26 * s,
    px + 46 * s, py + 42 * s, px + 30 * s, py + 40 * s)
  setColor({1,0.85,0.3}, alpha)
  love.graphics.circle("fill", px, py, 3 * s)
end
local function scoreText(i)
  local p = game.players[i]
  if opts.mode == "cricket" then return tostring(p.points or p.score or 0)
  elseif opts.mode == "reloj" then
    return (p.progress or 0) .. "/21"
  else return tostring(p.score or 0) end
end
local function drawPanel()
  local th = theme()
  setColor(th.panel)
  love.graphics.rectangle("fill", 468, 30, 158, 444, 14, 14)
  text(modeLabel(opts.mode):upper(), 468, 40, fonts.mid,
    {1,0.85,0.4}, "center", 158)
  local sub = ""
  if opts.mode == "cricket" then sub = "20-15 y bull"
  elseif opts.mode == "countup" then
    sub = "Ronda " .. math.min(game.round, 8) .. "/8"
  elseif opts.mode == "shanghai" then
    sub = "Ronda " .. math.min(game.round, 7) .. " · al "
      .. tostring(game.targetNumber)
  elseif opts.mode == "reloj" then sub = "1-20 y bull"
  else sub = opts.doubleOut and "Salida a doble" or "Salida libre" end
  text(sub, 468, 68, fonts.tiny, dim(), "center", 158)
  local y = 96
  for i, p in ipairs(players) do
    local active = (i == curIdx() and not game.winner)
    if active then
      setColor(PCOLORS[p.seat], 0.30)
      love.graphics.rectangle("fill", 476, y - 4, 142, 52, 8, 8)
    end
    setColor(PCOLORS[p.seat])
    love.graphics.circle("fill", 490, y + 10, 8)
    -- Nombre y puntuación sin pisarse: con marcador largo el
    -- nombre se acorta (J1) en vez de tapar los números.
    local score = scoreText(i)
    local name = playerName(i)
    if fonts.small:getWidth(name)
        > 618 - 504 - fonts.mid:getWidth(score) - 6 then
      name = (p.kind == "ai" and "IA " or "J") .. p.seat
    end
    text(name, 504, y, fonts.small, ink())
    text(score, 540, y - 4, fonts.mid, ink(), "right", 78)
    if opts.mode == "cricket" then
      -- Marcas en rejilla 4+3: en una línea no cabían en el
      -- panel y se cortaban los últimos números. X = cerrado.
      local marks = game.players[i].marks or {}
      for idx, n in ipairs(E.CRICKET) do
        local m = math.min(marks[tostring(n)] or marks[n] or 0, 3)
        local sym = m == 3 and "X" or m == 0 and "·"
          or string.rep("/", m)
        local col = (idx - 1) % 4
        local row = math.floor((idx - 1) / 4)
        text((n == 25 and "B" or n) .. ":" .. sym,
          478 + col * 36, y + 23 + row * 15, fonts.tiny,
          m == 3 and {0.45,0.90,0.50} or dim(), "center", 36)
      end
    elseif opts.mode == "reloj" then
      local t = game.players[i].target
      text("le toca: " .. (t == 25 and "bull" or tostring(t)),
        482, y + 24, fonts.tiny, dim())
    else
      local avg = ""
      local gp = game.players[i]
      if gp.turnsPlayed and gp.turnsPlayed > 0 and gp.dartsThrown then
        avg = "dardos " .. gp.dartsThrown
      end
      text(avg, 482, y + 24, fonts.tiny, dim())
    end
    y = y + 58
  end
  -- Dardos del turno
  y = math.max(y + 6, 340)
  text("Turno", 482, y, fonts.small, dim()); y = y + 22
  for d = 1, 3 do
    local dart = turnDarts[d]
    setColor(dart and PCOLORS[players[dart.seat].seat] or {0.4,0.4,0.45})
    love.graphics.circle("fill", 492 + (d - 1) * 44, y + 8, 7)
    text(dart and dart.label or "·", 472 + (d - 1) * 44, y + 18,
      fonts.tiny, ink(), "center", 44)
  end
  local total = 0
  for _, d in ipairs(turnDarts) do total = total + d.points end
  if #turnDarts > 0 then
    text("Suma: " .. total, 468, y + 40, fonts.small, ink(), "center", 158)
  end
end
local function drawPower()
  if not (phase == "aim" and isMyTurn()) then return end
  local x, y, w = 60, 452, 356
  setColor({0,0,0}, 0.45)
  love.graphics.rectangle("fill", x, y, w, 14, 6, 6)
  setColor({0.25,0.75,0.35}, 0.85) -- zona verde 58-82
  love.graphics.rectangle("fill", x + w * 0.58, y, w * 0.24, 14)
  if charging then
    local c = (power >= 58 and power <= 82) and {0.4,0.95,0.45}
      or {0.95,0.6,0.25}
    setColor(c)
    love.graphics.rectangle("fill", x, y, w * power / 100, 14, 6, 6)
  end
  text("POTENCIA", x, y - 16, fonts.tiny, dim())
end
local function drawGame()
  drawBoard(); drawPanel()
  for _, d in ipairs(turnDarts) do
    if not d.bounce then
      drawDart(d.x, d.y, PCOLORS[players[d.seat].seat], 0.85)
    end
  end
  if phase == "flight" and flight then
    local t = math.min(1, flight.t / flight.dur)
    local scale = 2.2 - 1.35 * t
    local drop = flight.bounce and (t * t * 0.5) or 0
    drawDart(flight.x, flight.y + drop,
      PCOLORS[curPlayer().seat], scale, 0.55 + 0.45 * t)
  end
  if phase == "aim" and isMyTurn() then
    local rx, ry = reticle()
    local px, py = BCX + rx * BR, BCY + ry * BR
    local _, _, amp = sway()
    setColor({1,0.9,0.3}, 0.9)
    love.graphics.circle("line", px, py, 10 + amp * BR * 0.7)
    love.graphics.line(px - 16, py, px - 5, py)
    love.graphics.line(px + 5, py, px + 16, py)
    love.graphics.line(px, py - 16, px, py - 5)
    love.graphics.line(px, py + 5, px, py + 16)
    setColor({1,0.35,0.3})
    love.graphics.circle("fill", px, py, 2.5)
  end
  for _, q in ipairs(particles) do
    setColor(q.c, math.max(0, q.life * 2))
    love.graphics.circle("fill", q.x, q.y, 2.5)
  end
  drawPower()
  text(message, 18, 6, fonts.small, ink(), "left", 440)
  if hint ~= "" then text(hint, 472, 438, fonts.tiny, {1,0.85,0.4},
    "center", 150) end
  if bannerT > 0 then
    setColor({0,0,0}, 0.45)
    love.graphics.rectangle("fill", 120, 200, 400, 74, 14, 14)
    text(modeLabel(opts.mode), 120, 210, fonts.big, ink(), "center", 400)
    text(#players .. " jugadores", 120, 248, fonts.small, dim(),
      "center", 400)
  end
end
local function drawMenu()
  drawBoard()
  setColor({0,0,0}, 0.55)
  love.graphics.rectangle("fill", 0, 0, W, H)
  text("DIANA ELECTRÓNICA", 0, 26, fonts.big, ink(), "center", W)
  text("Juegos del bar · 301 · Cricket · Shanghai · LAN",
    0, 66, fonts.small, dim(), "center", W)
  local startY, rowH, visible = 104, 26, 13
  local first = math.max(1, math.min(menuSel - 6, #menuItems - visible + 1))
  if first < 1 then first = 1 end
  for row = 0, visible - 1 do
    local i = first + row
    local item = menuItems[i]; if not item then break end
    local y = startY + row * rowH
    if i == menuSel then
      setColor({0.92,0.75,0.35}, 0.85)
      love.graphics.rectangle("fill", 150, y - 2, 340, 24, 8, 8)
      text(item.label, 150, y, fonts.small, {0.12,0.10,0.08},
        "center", 340)
    else
      text(item.label, 150, y, fonts.small, ink(), "center", 340)
    end
  end
  text("Cruceta elegir · L1/R1 cambiar · A confirmar",
    0, 448, fonts.tiny, dim(), "center", W)
  if message ~= "" then
    text(message, 0, 426, fonts.tiny, {1,0.7,0.5}, "center", W)
  end
end
local function drawLan()
  setColor(theme().bg); love.graphics.rectangle("fill", 0, 0, W, H)
  text("LAN — DIANA", 0, 40, fonts.big, ink(), "center", W)
  if state == "lanwait" then
    text(lanStatus, 40, 140, fonts.mid, ink(), "center", 560)
    if lanMyIp then
      text("Tu IP: " .. lanMyIp, 0, 210, fonts.small, dim(), "center", W)
    end
    text("Modo: " .. modeLabel(opts.mode) .. " · Mesa: "
      .. lanLobby.players .. " humanos + " .. lanLobby.ai .. " IA",
      0, 250, fonts.small, ink(), "center", W)
    if lanRole == "host" then
      text("A empezar · L1/R1 IA de relleno · B salir",
        0, 420, fonts.tiny, dim(), "center", W)
    else
      text("B salir", 0, 420, fonts.tiny, dim(), "center", W)
    end
  elseif state == "lanjoin" then
    text("Mesas en tu Wi-Fi:", 0, 110, fonts.mid, ink(), "center", W)
    local y = 160
    local rows = {}
    for _, d in ipairs(lanDiscovered) do
      rows[#rows+1] = d.ip .. " · " .. modeLabel(d.mode)
        .. " · " .. d.players .. " en mesa"
    end
    rows[#rows+1] = "Unirse a " .. opts.joinIp .. " (guardada)"
    rows[#rows+1] = "Editar IP a mano"
    for i, label in ipairs(rows) do
      if i == savedSel then
        setColor({0.92,0.75,0.35}, 0.85)
        love.graphics.rectangle("fill", 130, y - 2, 380, 26, 8, 8)
        text(label, 130, y, fonts.small, {0.12,0.10,0.08}, "center", 380)
      else
        text(label, 130, y, fonts.small, ink(), "center", 380)
      end
      y = y + 34
    end
    if #lanDiscovered == 0 then
      text("Buscando… si no aparece, IP a mano.",
        0, y + 10, fonts.tiny, dim(), "center", W)
    end
  elseif state == "ipedit" then
    text("IP del anfitrión", 0, 130, fonts.mid, ink(), "center", W)
    for i = 1, 4 do
      local x = 170 + (i - 1) * 80
      if i == ipSel then
        setColor({0.92,0.75,0.35}, 0.85)
        love.graphics.rectangle("fill", x, 190, 64, 44, 8, 8)
        text(tostring(ipOctets[i]), x, 198, fonts.mid,
          {0.12,0.10,0.08}, "center", 64)
      else
        text(tostring(ipOctets[i]), x, 198, fonts.mid, ink(),
          "center", 64)
      end
      if i < 4 then text(".", x + 64, 198, fonts.mid, dim()) end
    end
    text("Cruceta cambiar · A guardar · B atrás",
      0, 420, fonts.tiny, dim(), "center", W)
  end
end
function love.draw()
  setColor(theme().bg); love.graphics.rectangle("fill", 0, 0, W, H)
  if state == "menu" then drawMenu()
  elseif state == "lanwait" or state == "lanjoin" or state == "ipedit" then
    drawLan()
  elseif state == "stats" then
    text("ESTADÍSTICAS", 0, 50, fonts.big, ink(), "center", W)
    local lines = {
      "Partidas: " .. statsAll.matches,
      "Victorias por asiento: " .. table.concat(statsAll.wins, " · "),
      "Mejor turno: " .. statsAll.bestTurn,
      "Turnos de 100+: " .. statsAll.ton80,
    }
    for i, s in ipairs(lines) do
      text(s, 0, 140 + i * 40, fonts.mid, ink(), "center", W)
    end
    text("A/B volver", 0, 420, fonts.tiny, dim(), "center", W)
  elseif game then
    drawGame()
    if state == "pause" then
      setColor({0,0,0}, 0.6); love.graphics.rectangle("fill", 0, 0, W, H)
      text("PAUSA", 0, 120, fonts.big, ink(), "center", W)
      local items = { "Seguir", mode == "lan" and "Abandonar (IA)"
        or "Reiniciar partida", "Salir al menú" }
      for i, label in ipairs(items) do
        local y = 200 + i * 42
        if i == pauseSel then
          setColor({0.92,0.75,0.35}, 0.9)
          love.graphics.rectangle("fill", 190, y - 3, 260, 32, 8, 8)
          text(label, 190, y, fonts.mid, {0.12,0.10,0.08}, "center", 260)
        else
          text(label, 190, y, fonts.mid, ink(), "center", 260)
        end
      end
    elseif state == "over" then
      setColor({0,0,0}, 0.55); love.graphics.rectangle("fill", 0, 0, W, H)
      local title = "FIN DE LA PARTIDA"
      if game.winner then
        title = "¡Gana " .. playerName(game.winner) .. "!"
      elseif game.draw then title = "¡Empate!" end
      text(title, 0, 150, fonts.big, {1,0.85,0.4}, "center", W)
      local y = 220
      for i in ipairs(players) do
        text(playerName(i) .. "  " .. scoreText(i), 0, y, fonts.mid,
          ink(), "center", W)
        y = y + 34
      end
      text(message, 0, y + 16, fonts.small, dim(), "center", W)
      text(mode == "lan" and "A revancha (todos) · B menú"
        or "A revancha · B menú", 0, 420, fonts.tiny, dim(), "center", W)
      for _, q in ipairs(confetti) do
        setColor(q.c)
        love.graphics.push()
        love.graphics.translate(q.x, q.y); love.graphics.rotate(q.rot)
        love.graphics.rectangle("fill", -4, -2, 8, 4)
        love.graphics.pop()
      end
    end
  end
end

-- Estado para harness de pruebas (no afecta al juego).
function love.getStateForTest()
  local labels = {}
  for _, item in ipairs(menuItems) do labels[#labels+1] = item.label end
  return { state=state, phase=phase, mode=opts.mode,
    menuLabels=labels, menuSel=menuSel, menuCount=#menuItems,
    seats=table.concat(opts.seats, ","), theme=opts.theme,
    players=players and #players or 0,
    turn=game and game.current or 0,
    winner=game and game.winner or nil,
    darts=#turnDarts, message=message,
    scores=game and (function()
      local s = {}
      for i in ipairs(players) do s[i] = scoreText(i) end
      return table.concat(s, ",")
    end)() or "",
    lanRole=lanRole, lanMySeat=lanMySeat, lanStatus=lanStatus,
    aimX=aimX, aimY=aimY, power=power }
end
