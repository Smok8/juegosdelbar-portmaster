-- Cuatro en raya para PortMaster (v1, Smok).
-- Juego propio en LÖVE inspirado en el estilo de las apps de HeyPuter que
-- ya tenemos (ajedrez, solitario, damas): español, 640x480, todo con mando.
-- Contra la máquina (minimax alfa-beta, 4 niveles), dos jugadores en la
-- misma consola y LAN entre dos consolas. Sin assets: todo dibujado por
-- código y sonidos sintetizados.
-- Controles (rótulos físicos H700, índices raw, una sola fuente):
--   Cruceta/stick elegir columna   A soltar ficha / confirmar
--   B atrás                        X deshacer
--   Y pista                        Start pausa
--   L/R en menús cambiar opción    Select+Start salir
local engine = require("engine")
local lan = require("lan")
local Game = engine.Game

local W, H = 640, 480
local BX, BY, CELL = 28, 96, 58
local PANEL_X = 452
local BTN = { A = 4, B = 5, Y = 6, X = 7, L1 = 8, R1 = 9, SELECT = 10, START = 11 }
local fonts, sounds
local state = "menu" -- menu|game|pause|over|lanwait|lanjoin|ipedit|drawoffer
local menuItems, menuSel = {}, 1
local CLOCKS = {
  { id = "sin", label = "Sin reloj", secs = 0 },
  { id = "1", label = "1 minuto", secs = 60 },
  { id = "3", label = "3 minutos", secs = 180 },
  { id = "5", label = "5 minutos", secs = 300 },
  { id = "10", label = "10 minutos", secs = 600 },
}
local BOARD_THEMES = {
  { id = "azul", label = "Azul clásico", board = { 0.16, 0.32, 0.72 },
    hole = { 0.08, 0.12, 0.28 }, edge = { 0.10, 0.20, 0.48 } },
  { id = "verde", label = "Verde", board = { 0.18, 0.48, 0.30 },
    hole = { 0.08, 0.20, 0.13 }, edge = { 0.12, 0.34, 0.20 } },
  { id = "morado", label = "Morado", board = { 0.42, 0.24, 0.62 },
    hole = { 0.18, 0.10, 0.30 }, edge = { 0.30, 0.16, 0.46 } },
  { id = "madera", label = "Madera", board = { 0.62, 0.44, 0.28 },
    hole = { 0.30, 0.20, 0.12 }, edge = { 0.44, 0.30, 0.18 } },
  { id = "gris", label = "Gris oscuro", board = { 0.30, 0.31, 0.36 },
    hole = { 0.12, 0.12, 0.15 }, edge = { 0.20, 0.21, 0.25 } },
}
local PIECE_STYLES = {
  { id = "clasico", label = "Rojo y amarillo", names = { r = "Rojo", y = "Amarillo" },
    r = { 0.88, 0.20, 0.18 }, y = { 0.98, 0.80, 0.16 } },
  { id = "azul", label = "Rojo y azul", names = { r = "Rojo", y = "Azul" },
    r = { 0.88, 0.20, 0.18 }, y = { 0.20, 0.42, 0.88 } },
  { id = "verde", label = "Verde y naranja", names = { r = "Verde", y = "Naranja" },
    r = { 0.22, 0.72, 0.34 }, y = { 0.96, 0.52, 0.14 } },
  { id = "bn", label = "Blanco y negro", names = { r = "Blanco", y = "Negro" },
    r = { 0.95, 0.93, 0.88 }, y = { 0.16, 0.15, 0.16 } },
}
local opts = { side = "r", level = "medio", mode = "ai", tc = "sin",
  joinIp = "192.168.1.100", boardTheme = "azul", pieceStyle = "clasico",
  sound = true }
local game, humanColor, starter = nil, "r", "r"
local cursorCol, message = 4, ""
local clocks = { r = 0, y = 0 }
local score = { r = 0, y = 0, draw = 0 }
local aiTimer, anim, hintCol, hintTimer = nil, nil, nil, 0
local lanRole, lanServer, lanConn, lanBuf = nil, nil, nil, ""
local lanUdp, lanAnnounceTimer, lanDiscovered = nil, 0, {}
local lanMyIp, lanStatus, lanRematchMine, lanRematchTheirs = nil, "", false, false
local ipOctets, ipSel, savedSel = { 192, 168, 1, 100 }, 1, 1
local hatPrev, repeatTimer = "c", 0

local function clockCfg()
  for _, c in ipairs(CLOCKS) do if c.id == opts.tc then return c end end
  return CLOCKS[1]
end
local function conReloj() return clockCfg().secs > 0 end
local function boardTheme()
  for _, t in ipairs(BOARD_THEMES) do if t.id == opts.boardTheme then return t end end
  return BOARD_THEMES[1]
end
local function pieceStyle()
  for _, t in ipairs(PIECE_STYLES) do if t.id == opts.pieceStyle then return t end end
  return PIECE_STYLES[1]
end
local function colorName(c) return pieceStyle().names[c] end
local function cycleIn(list, id, dir)
  local i = 1
  for j, t in ipairs(list) do if t.id == id then i = j end end
  return list[(i - 1 + dir) % #list + 1].id
end

local function makeTone(freq, dur, vol)
  local rate = 22050
  local data = love.sound.newSoundData(math.floor(rate * dur), rate, 16, 1)
  for i = 0, data:getSampleCount() - 1 do
    local env = 1 - i / data:getSampleCount()
    data:setSample(i, math.sin(2 * math.pi * freq * i / rate) * vol * env)
  end
  return love.audio.newSource(data, "static")
end
local function play(name)
  if opts.sound and sounds and sounds[name] then
    sounds[name]:stop(); sounds[name]:play()
  end
end

local function saveSettings()
  pcall(function() love.filesystem.write("ajustes.txt", table.concat({
    "side=" .. opts.side, "level=" .. opts.level, "tc=" .. opts.tc,
    "join_ip=" .. opts.joinIp, "board_theme=" .. opts.boardTheme,
    "piece_style=" .. opts.pieceStyle,
    "sound=" .. (opts.sound and "1" or "0") }, "\n") .. "\n") end)
end
local function saveScore()
  pcall(function() love.filesystem.write("marcador.txt",
    string.format("%d %d %d\n", score.r, score.y, score.draw)) end)
end
local function loadSettings()
  local content = love.filesystem.read("ajustes.txt")
  if content then
    local kv = {}
    for k, v in content:gmatch("([%w_]+)=([^\n\r]+)") do kv[k] = v end
    if kv.side == "r" or kv.side == "y" then opts.side = kv.side end
    if engine.LEVELS[kv.level] then opts.level = kv.level end
    if kv.tc then
      for _, c in ipairs(CLOCKS) do if c.id == kv.tc then opts.tc = c.id end end
    end
    if kv.join_ip and kv.join_ip:match("^%d+%.%d+%.%d+%.%d+$") then
      opts.joinIp = kv.join_ip
    end
    for _, t in ipairs(BOARD_THEMES) do
      if t.id == kv.board_theme then opts.boardTheme = t.id end
    end
    for _, t in ipairs(PIECE_STYLES) do
      if t.id == kv.piece_style then opts.pieceStyle = t.id end
    end
    if kv.sound == "0" then opts.sound = false end
  end
  local sc = love.filesystem.read("marcador.txt")
  if sc then
    local r, y, d = sc:match("(%d+) (%d+) (%d+)")
    if r then score = { r = tonumber(r), y = tonumber(y), draw = tonumber(d) } end
  end
end

local function saveGame()
  if not game or opts.mode == "lan" or game:status().over then return end
  pcall(function() love.filesystem.write("partida.txt", table.concat({
    "v1", opts.mode, opts.level, humanColor, opts.tc, starter,
    game:serialize(),
    string.format("%.2f %.2f", clocks.r, clocks.y) }, "\n") .. "\n") end)
end
local function loadSave()
  local content = love.filesystem.read("partida.txt")
  if not content then return nil end
  local lines = {}
  for line in (content .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
  if lines[1] ~= "v1" or #lines < 8 then return nil end
  local g = engine.fromMoves(lines[6] == "y" and "y" or "r", lines[7] or "")
  if not g or g:status().over then return nil end
  local cr, cy = (lines[8] or ""):match("([%d%.]+) ([%d%.]+)")
  return { game = g, mode = lines[2] == "2p" and "2p" or "ai",
    level = engine.LEVELS[lines[3]] and lines[3] or "medio",
    human = lines[4] == "y" and "y" or "r",
    tc = lines[5], starter = lines[6] == "y" and "y" or "r",
    clockR = tonumber(cr) or 0, clockY = tonumber(cy) or 0 }
end

local function statusMessage()
  if not game then return "" end
  local st = game:status()
  if st.over then
    if st.draw then return "¡Tablas! Tablero lleno" end
    if opts.mode == "2p" then
      return "¡Cuatro en raya! Gana " .. colorName(st.winner):lower()
    elseif st.winner == humanColor then return "¡Cuatro en raya! ¡Ganas tú!"
    else return "Cuatro en raya de " ..
      (opts.mode == "lan" and "tu rival" or "la máquina") end
  end
  if opts.mode == "ai" and game:turn() ~= humanColor then
    return "Pensando…"
  end
  if opts.mode == "lan" and game:turn() ~= humanColor then
    return "Turno de tu rival…"
  end
  if opts.mode == "2p" then
    return "Turno: " .. colorName(game:turn())
  end
  return "Tu turno (" .. colorName(humanColor):lower() .. ")"
end

local lanSend, endGame
local function afterDrop(source)
  hintCol = nil
  local st = game:status()
  message = statusMessage()
  if st.over then
    if st.draw then score.draw = score.draw + 1
    else score[st.winner] = score[st.winner] + 1 end
    saveScore()
    if opts.mode ~= "lan" then love.filesystem.remove("partida.txt") end
    state = "over"
    play(st.winner == humanColor or opts.mode == "2p" and "win" or "over")
  else
    state = "game"
    saveGame()
    if opts.mode == "ai" and game:turn() ~= humanColor then aiTimer = 0.45 end
  end
  if opts.mode == "lan" and source == "local" and lanSend then
    local last = game.history[#game.history]
    if last then lanSend(lan.encodeMove(last.col, clocks.r, clocks.y)) end
  end
end
local function applyDrop(col, source)
  local mv = game:drop(col)
  if not mv then play("error"); return nil end
  anim = { col = mv.col, row = mv.row, color = mv.color, t = 0 }
  play("drop")
  afterDrop(source)
  return mv
end
function endGame(winner, msg)
  if winner == "draw" then score.draw = score.draw + 1
  elseif winner then score[winner] = score[winner] + 1 end
  saveScore()
  if opts.mode ~= "lan" then love.filesystem.remove("partida.txt") end
  message, state = msg, "over"
  play("over")
end

local function startGame(fromSave, keepStarter)
  lanRematchMine, lanRematchTheirs = false, false
  anim, hintCol, aiTimer = nil, nil, nil
  if fromSave then
    game = fromSave.game
    opts.mode, opts.level, humanColor, starter =
      fromSave.mode, fromSave.level, fromSave.human, fromSave.starter
    for _, c in ipairs(CLOCKS) do if c.id == fromSave.tc then opts.tc = c.id end end
    clocks = { r = fromSave.clockR, y = fromSave.clockY }
  else
    if not keepStarter then starter = opts.side end
    if opts.mode ~= "lan" then humanColor = opts.side end
    if opts.mode == "2p" and not keepStarter then starter = "r" end
    game = Game.new(starter)
    clocks = { r = clockCfg().secs, y = clockCfg().secs }
  end
  cursorCol = 4
  message = statusMessage()
  state = "game"
  if opts.mode == "ai" and game:turn() ~= humanColor then aiTimer = 0.6 end
  if not fromSave then saveGame() end
end
local function rematchLocal()
  starter = engine.other(starter)
  if opts.mode == "ai" then
    -- En la revancha sales tú o la máquina por turnos: cambia quien abre.
    startGame(nil, true)
  else
    startGame(nil, true)
  end
end

local function buildMenu()
  menuItems = {}
  if loadSave() then
    menuItems[#menuItems + 1] = { label = "Continuar partida", action = "continue" }
  end
  menuItems[#menuItems + 1] = { label = "Contra la máquina", action = "ai" }
  menuItems[#menuItems + 1] = { label = "Dos jugadores (local)", action = "2p" }
  menuItems[#menuItems + 1] = { label = "LAN: crear partida", action = "lancreate" }
  menuItems[#menuItems + 1] = { label = "LAN: unirse", action = "lanjoin" }
  menuItems[#menuItems + 1] = { label = "Tu color: " .. colorName(opts.side)
    .. " (sales)", action = "side" }
  menuItems[#menuItems + 1] = { label = "Nivel: "
    .. engine.LEVELS[opts.level].label, action = "level" }
  menuItems[#menuItems + 1] = { label = "Reloj: " .. clockCfg().label, action = "clock" }
  menuItems[#menuItems + 1] = { label = "Tablero: " .. boardTheme().label, action = "boardtheme" }
  menuItems[#menuItems + 1] = { label = "Fichas: " .. pieceStyle().label, action = "piecestyle" }
  menuItems[#menuItems + 1] = { label = "Sonido: " .. (opts.sound and "sí" or "no"), action = "sound" }
  menuItems[#menuItems + 1] = { label = "Marcador: " .. colorName("r") .. " "
    .. score.r .. " · " .. score.y .. " " .. colorName("y")
    .. " (tablas " .. score.draw .. ")", action = "score" }
  menuItems[#menuItems + 1] = { label = "Salir", action = "quit" }
  menuSel = math.max(1, math.min(menuSel, #menuItems))
end
local function cycleLevel(dir)
  local i = 1
  for j, l in ipairs(engine.LEVEL_ORDER) do if l == opts.level then i = j end end
  opts.level = engine.LEVEL_ORDER[(i - 1 + dir) % #engine.LEVEL_ORDER + 1]
end

local lanCreate, lanJoinScreen
local function menuActivate()
  local item = menuItems[menuSel]
  if not item then return end
  play("click")
  local a = item.action
  if a == "continue" then startGame(loadSave())
  elseif a == "ai" then opts.mode = "ai"; startGame()
  elseif a == "2p" then opts.mode = "2p"; startGame()
  elseif a == "lancreate" then lanCreate()
  elseif a == "lanjoin" then lanJoinScreen()
  elseif a == "side" then
    opts.side = engine.other(opts.side); saveSettings(); buildMenu()
  elseif a == "level" then cycleLevel(1); saveSettings(); buildMenu()
  elseif a == "clock" then opts.tc = cycleIn(CLOCKS, opts.tc, 1); saveSettings(); buildMenu()
  elseif a == "boardtheme" then
    opts.boardTheme = cycleIn(BOARD_THEMES, opts.boardTheme, 1); saveSettings(); buildMenu()
  elseif a == "piecestyle" then
    opts.pieceStyle = cycleIn(PIECE_STYLES, opts.pieceStyle, 1); saveSettings(); buildMenu()
  elseif a == "sound" then opts.sound = not opts.sound; saveSettings(); buildMenu()
  elseif a == "score" then
    score = { r = 0, y = 0, draw = 0 }; saveScore(); buildMenu()
    message = "Marcador a cero"
  elseif a == "quit" then love.event.quit() end
end
local function menuAdjust(dir)
  local item = menuItems[menuSel]
  if not item then return end
  local a = item.action
  if a == "side" then opts.side = engine.other(opts.side)
  elseif a == "level" then cycleLevel(dir)
  elseif a == "clock" then opts.tc = cycleIn(CLOCKS, opts.tc, dir)
  elseif a == "boardtheme" then opts.boardTheme = cycleIn(BOARD_THEMES, opts.boardTheme, dir)
  elseif a == "piecestyle" then opts.pieceStyle = cycleIn(PIECE_STYLES, opts.pieceStyle, dir)
  elseif a == "sound" then opts.sound = not opts.sound
  else return end
  saveSettings(); buildMenu(); play("click")
end

local function humanTurn()
  if state ~= "game" or not game or anim then return false end
  if opts.mode == "2p" then return true end
  return game:turn() == humanColor and aiTimer == nil
end

local lanClose, lanJoinActivate, rematchPressed
local function pressA()
  if state == "menu" then menuActivate()
  elseif state == "pause" then
    if opts.mode == "lan" then
      if lanSend then lanSend("RESIGN") end
      lanClose()
    end
    state = "menu"; buildMenu()
  elseif state == "over" then
    if opts.mode == "lan" and lanConn then rematchPressed()
    elseif opts.mode == "lan" then state = "menu"; buildMenu()
    else rematchLocal() end
  elseif state == "lanjoin" then lanJoinActivate()
  elseif state == "ipedit" then
    opts.joinIp = table.concat(ipOctets, ".")
    saveSettings(); lanJoinScreen(true)
  elseif state == "drawoffer" then
    if lanSend then lanSend("DRAWACCEPT") end
    endGame("draw", "Tablas acordadas")
  elseif humanTurn() then
    if game:full(cursorCol) then play("error"); message = "Columna llena"
    else applyDrop(cursorCol, "local") end
  end
end
local function pressB()
  if state == "pause" then state = "game"; play("click")
  elseif state == "over" then
    if opts.mode == "lan" then lanClose() end
    state = "menu"; buildMenu()
  elseif state == "lanwait" or state == "lanjoin" then
    lanClose(); state = "menu"; buildMenu()
  elseif state == "ipedit" then lanJoinScreen(true)
  elseif state == "drawoffer" then
    if lanSend then lanSend("DRAWDECLINE") end
    state = "game"; message = "Tablas rechazadas"; play("click")
  elseif state == "game" then
    state = "pause"; play("click")
  end
end
local function pressX()
  if state == "pause" and opts.mode == "lan" then
    if lanSend then lanSend("RESIGN") end
    endGame(engine.other(humanColor), "Te has rendido")
    return
  end
  if state ~= "game" or not game or opts.mode == "lan" or anim then return end
  if opts.mode == "ai" then
    if game:turn() ~= humanColor then return end
    game:undo(); game:undo()
  else game:undo() end
  play("click")
  hintCol = nil
  message = statusMessage()
  saveGame()
end
local function pressY()
  if state == "pause" and opts.mode == "lan" then
    if lanSend then lanSend("DRAW") end
    state = "game"; message = "Tablas ofrecidas…"; play("click")
  elseif humanTurn() and opts.mode ~= "lan" then
    hintCol = engine.bestMove(game:clone(), "dificil",
      function() return 0.5 end)
    hintTimer = 2.5
    if hintCol then cursorCol = hintCol end
    message = "Pista: columna " .. tostring(hintCol)
    play("click")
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
      savedSel = (savedSel - 1 + dr) % (#lanDiscovered + 2) + 1; play("click")
    end
    return
  end
  if state == "ipedit" then
    if df ~= 0 then ipSel = (ipSel - 1 + df) % 4 + 1; play("click")
    elseif dr ~= 0 then ipOctets[ipSel] = (ipOctets[ipSel] - dr) % 256; play("click") end
    return
  end
  if state ~= "game" then return end
  if df ~= 0 then
    cursorCol = math.max(1, math.min(engine.COLS, cursorCol + df))
    play("click")
  end
end

-- LAN ---------------------------------------------------------------------
function lanClose()
  if lanConn then pcall(function() lanConn:close() end) end
  if lanServer then pcall(function() lanServer:close() end) end
  if lanUdp then pcall(function() lanUdp:close() end) end
  lanConn, lanServer, lanUdp, lanRole, lanBuf = nil, nil, nil, nil, ""
  lanDiscovered = {}
end
function lanSend(line)
  if lanConn then pcall(function() lanConn:send(line .. "\n") end) end
end
function lanCreate()
  lanClose()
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
  lanServer, lanRole = server, "host"
  local udp = socket.udp()
  if udp then
    pcall(function() udp:setoption("broadcast", true) end)
    udp:settimeout(0); lanUdp = udp
  end
  lanAnnounceTimer = 0
  print("[cuatroenraya] LAN host ip=" .. tostring(lanMyIp) .. " tc=" .. opts.tc)
  lanStatus = "Esperando rival…"
  state = "lanwait"
end
function lanJoinScreen(keepDiscovery)
  if not keepDiscovery then lanClose() end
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
  print("[cuatroenraya] LAN connect " .. ip .. ":" .. tostring(port or lan.TCP_PORT)
    .. " -> " .. tostring(conn) .. " " .. tostring(cerr))
  if not conn then lanStatus = "Sin respuesta en " .. ip; play("error"); return end
  conn:settimeout(0)
  if lanUdp then pcall(function() lanUdp:close() end); lanUdp = nil end
  lanConn, lanRole, lanBuf = conn, "guest", ""
  opts.joinIp = ip
  saveSettings()
  lanSend("HELLO 1")
  lanStatus = "Conectado, esperando inicio…"
  state = "lanwait"
end
function lanJoinActivate()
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
function rematchPressed()
  lanRematchMine = true
  lanSend("REMATCH")
  message = "Revancha pedida…"
  if lanRematchTheirs then
    humanColor = engine.other(humanColor)
    starter = engine.other(starter)
    startGame(nil, true)
  end
end
local function lanHandle(msg)
  if msg.type == "hello" and lanRole == "host" then
    humanColor = opts.side
    starter = opts.side
    opts.mode = "lan"
    lanSend(string.format("START color=%s tc=%s starter=%s",
      engine.other(opts.side), opts.tc, starter))
    startGame(nil, true)
    message = "Rival conectado. " .. statusMessage()
  elseif msg.type == "start" and lanRole == "guest" then
    humanColor = msg.color
    starter = msg.starter
    for _, c in ipairs(CLOCKS) do if c.id == msg.tc then opts.tc = c.id end end
    opts.mode = "lan"
    startGame(nil, true)
    message = "Partida LAN. " .. statusMessage()
  elseif msg.type == "move" then
    if state ~= "game" and state ~= "pause" then return end
    if game:turn() == humanColor or game:full(msg.col) then
      message = "Movimiento rival inválido; conexión cortada"
      lanClose(); state = "over"; return
    end
    if msg.clockR then clocks.r, clocks.y = msg.clockR, msg.clockY end
    if not applyDrop(msg.col, "remote") then
      message = "Movimiento rival ilegal; conexión cortada"
      lanClose(); state = "over"
    end
  elseif msg.type == "resign" then
    endGame(humanColor, "El rival se ha rendido. ¡Ganas tú!")
  elseif msg.type == "draw" then
    if state == "game" then state = "drawoffer" end
  elseif msg.type == "drawaccept" then
    endGame("draw", "Tablas acordadas")
  elseif msg.type == "drawdecline" then
    message = "El rival rechaza las tablas"
  elseif msg.type == "rematch" then
    lanRematchTheirs = true
    if state == "over" then
      message = "El rival quiere revancha (A: aceptar)"
      if lanRematchMine then
        humanColor = engine.other(humanColor)
        starter = engine.other(starter)
        startGame(nil, true)
      end
    end
  elseif msg.type == "end" then
    if state == "game" or state == "pause" then
      local winner = msg.result == "r" and "r" or msg.result == "y" and "y"
        or "draw"
      endGame(winner, msg.reason == "timeout"
        and "Tiempo agotado" or "Fin de la partida")
    end
  end
end
local function lanPoll(dt)
  if lanRole == "host" and lanServer and not lanConn then
    lanAnnounceTimer = lanAnnounceTimer - dt
    if lanAnnounceTimer <= 0 and lanUdp and lanMyIp then
      lanAnnounceTimer = 1
      local packet = lan.encodeAnnounce(lanMyIp, lan.TCP_PORT, opts.tc, opts.side)
      lanUdp:sendto(packet, "255.255.255.255", lan.UDP_PORT)
      lanUdp:sendto(packet, lan.broadcastOf(lanMyIp), lan.UDP_PORT)
    end
    local conn = lanServer:accept()
    if conn then
      conn:settimeout(0)
      lanConn, lanBuf = conn, ""
      lanStatus = "Rival conectado…"
      if lanUdp then pcall(function() lanUdp:close() end); lanUdp = nil end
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
          found.seen = love.timer.getTime()
          found.tc, found.hostColor = ann.tc, ann.hostColor
        else
          lanDiscovered[#lanDiscovered + 1] = { ip = ann.ip, port = ann.port,
            tc = ann.tc, hostColor = ann.hostColor, seen = love.timer.getTime() }
          play("click")
        end
      end
    end
    local now = love.timer.getTime()
    for i = #lanDiscovered, 1, -1 do
      if now - lanDiscovered[i].seen > 4 then table.remove(lanDiscovered, i) end
    end
  end
  if lanConn then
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
          if msg then lanHandle(msg) end
          if not lanConn then break end
        end
      end
      if err == "closed" then
        if state == "game" or state == "pause" then
          endGame(nil, "Rival desconectado")
        elseif state == "lanwait" then lanStatus = "Conexión cerrada" end
        lanConn = nil
        break
      elseif not data then break end
    end
  end
end

function love.load()
  fonts = {
    title = love.graphics.newFont(36), big = love.graphics.newFont(22),
    mid = love.graphics.newFont(17), small = love.graphics.newFont(14),
    tiny = love.graphics.newFont(12),
  }
  local ok, snd = pcall(function() return {
    click = makeTone(660, 0.05, 0.22), drop = makeTone(330, 0.10, 0.32),
    error = makeTone(160, 0.12, 0.25), win = makeTone(784, 0.35, 0.3),
    over = makeTone(392, 0.3, 0.3) } end)
  sounds = ok and snd or {}
  math.randomseed(os.time())
  loadSettings()
  buildMenu()
  print("[cuatroenraya] v1 cargado joinIp=" .. opts.joinIp .. " saveDir=" .. love.filesystem.getSaveDirectory())
end

function love.joystickpressed(joystick, button)
  print(string.format("[cuatroenraya] boton raw=%d estado=%s", button, state))
  if button == BTN.A then pressA()
  elseif button == BTN.B then pressB()
  elseif button == BTN.X then pressX()
  elseif button == BTN.Y then pressY()
  elseif button == BTN.L1 then
    if state == "menu" then menuAdjust(-1) else moveCursor(-1, 0) end
  elseif button == BTN.R1 then
    if state == "menu" then menuAdjust(1) else moveCursor(1, 0) end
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
  if anim then
    anim.t = anim.t + dt * 3.2
    if anim.t >= 1 then anim = nil end
  end
  if hintTimer > 0 then
    hintTimer = hintTimer - dt
    if hintTimer <= 0 then hintCol = nil end
  end
  if state == "game" and game and conReloj() and not game:status().over then
    local turn = game:turn()
    clocks[turn] = clocks[turn] - dt
    if clocks[turn] <= 0 then
      clocks[turn] = 0
      local winner = engine.other(turn)
      if opts.mode == "lan" and lanSend then
        lanSend(string.format("END %s timeout", winner))
      end
      endGame(winner, "Tiempo agotado. Gana " .. colorName(winner):lower())
    end
  end
  if aiTimer then
    aiTimer = aiTimer - dt
    if aiTimer <= 0 and state == "game" and not anim then
      aiTimer = nil
      local col = engine.bestMove(game, opts.level)
      if col then applyDrop(col, "ai") end
    elseif aiTimer <= 0 then aiTimer = 0.05 end
  end
  lanPoll(dt)
end

-- Dibujo -------------------------------------------------------------------
local function cellCenter(col, row)
  return BX + (col - 0.5) * CELL, BY + (engine.ROWS - row + 0.5) * CELL
end
local function drawDisc(x, y, radius, color, alpha)
  local st = pieceStyle()
  local base = st[color]
  love.graphics.setColor(base[1], base[2], base[3], alpha or 1)
  love.graphics.circle("fill", x, y, radius)
  love.graphics.setColor(0, 0, 0, 0.25 * (alpha or 1))
  love.graphics.circle("line", x, y, radius)
  love.graphics.setColor(1, 1, 1, 0.35 * (alpha or 1))
  love.graphics.circle("fill", x - radius * 0.32, y - radius * 0.36, radius * 0.20)
  love.graphics.setColor(0, 0, 0, 0.18 * (alpha or 1))
  love.graphics.circle("line", x, y, radius * 0.62)
end
local function drawBoard(x, y, cell, g, mini)
  local th = boardTheme()
  love.graphics.setColor(th.edge)
  love.graphics.rectangle("fill", x - 6, y - 6,
    engine.COLS * cell + 12, engine.ROWS * cell + 12, 12, 12)
  love.graphics.setColor(th.board)
  love.graphics.rectangle("fill", x, y,
    engine.COLS * cell, engine.ROWS * cell, 8, 8)
  local winSet = {}
  if g and g.winLine then
    for _, p in ipairs(g.winLine) do winSet[p[1] .. "," .. p[2]] = true end
  end
  local pulse = 0.5 + 0.5 * math.sin(love.timer.getTime() * 6)
  for c = 1, engine.COLS do
    for r = 1, engine.ROWS do
      local cx = x + (c - 0.5) * cell
      local cy = y + (engine.ROWS - r + 0.5) * cell
      love.graphics.setColor(th.hole)
      love.graphics.circle("fill", cx, cy, cell * 0.42)
      local v = g and g.cells[c][r]
      local isAnim = anim and not mini and anim.col == c and anim.row == r
      if v and not isAnim then
        drawDisc(cx, cy, cell * 0.42, v)
        if winSet[c .. "," .. r] then
          love.graphics.setColor(1, 1, 1, 0.35 + 0.55 * pulse)
          love.graphics.setLineWidth(3)
          love.graphics.circle("line", cx, cy, cell * 0.47)
          love.graphics.setLineWidth(1)
        end
      end
    end
  end
  if anim and not mini then
    local cx = x + (anim.col - 0.5) * cell
    local targetY = y + (engine.ROWS - anim.row + 0.5) * cell
    local startY = y - cell * 0.6
    local t = math.min(1, anim.t)
    local ease = t * t
    drawDisc(cx, startY + (targetY - startY) * ease, cell * 0.42, anim.color)
  end
  if g and #g.history > 0 and not mini then
    local last = g.history[#g.history]
    local cx = x + (last.col - 0.5) * cell
    local cy = y + (engine.ROWS - last.row + 0.5) * cell
    love.graphics.setColor(1, 1, 1, 0.8)
    love.graphics.circle("fill", cx, cy, 3)
  end
end
local function fmtClock(secs)
  secs = math.max(0, math.ceil(secs))
  return string.format("%d:%02d", math.floor(secs / 60), secs % 60)
end
local function drawPanel()
  local x = PANEL_X
  love.graphics.setColor(0.13, 0.14, 0.20)
  love.graphics.rectangle("fill", x, 84, 160, 360, 10, 10)
  love.graphics.setFont(fonts.mid)
  love.graphics.setColor(1, 1, 1)
  local modeLabel = opts.mode == "ai"
    and ("Máquina · " .. engine.LEVELS[opts.level].label)
    or opts.mode == "lan" and "LAN" or "Dos jugadores"
  love.graphics.printf(modeLabel, x + 8, 94, 144, "center")
  -- Marcador
  drawDisc(x + 22, 140, 13, "r")
  drawDisc(x + 138, 140, 13, "y")
  love.graphics.setFont(fonts.title)
  love.graphics.setColor(1, 1, 1)
  love.graphics.printf(score.r .. " - " .. score.y, x + 8, 122, 144, "center")
  love.graphics.setFont(fonts.tiny)
  love.graphics.setColor(0.75, 0.78, 0.85)
  love.graphics.printf("tablas " .. score.draw, x + 8, 162, 144, "center")
  if game then
    love.graphics.setFont(fonts.small)
    love.graphics.setColor(1, 1, 1)
    love.graphics.printf(message, x + 8, 188, 144, "center")
    if conReloj() then
      love.graphics.setFont(fonts.big)
      for i, c in ipairs({ "r", "y" }) do
        local yy = 248 + (i - 1) * 44
        drawDisc(x + 26, yy + 12, 11, c)
        if clocks[c] < 10 and game:turn() == c then
          love.graphics.setColor(1, 0.35, 0.3)
        else love.graphics.setColor(1, 1, 1) end
        love.graphics.print(fmtClock(clocks[c]), x + 48, yy)
      end
    end
    love.graphics.setFont(fonts.tiny)
    love.graphics.setColor(0.75, 0.78, 0.85)
    love.graphics.printf("fichas: " .. #game.history .. " / 42",
      x + 8, 344, 144, "center")
  end
  love.graphics.setFont(fonts.tiny)
  love.graphics.setColor(0.65, 0.68, 0.78)
  local help = state == "over"
    and "A revancha\nB menú"
    or "Cruceta columna\nA soltar · X deshacer\nY pista · Start pausa"
  if opts.mode == "lan" then
    help = state == "over" and "A revancha\nB menú"
      or "Cruceta columna\nA soltar\nStart pausa"
  end
  love.graphics.printf(help, x + 8, 376, 144, "center")
end
local function drawGame()
  love.graphics.setFont(fonts.big)
  love.graphics.setColor(1, 1, 1)
  love.graphics.print("Cuatro en raya", 28, 18)
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.75, 0.78, 0.85)
  love.graphics.print("Select+Start salir", 452, 24)
  -- Flecha y ficha fantasma sobre la columna elegida
  if state == "game" and game and not game:status().over then
    local cx = BX + (cursorCol - 0.5) * CELL
    local turn = game:turn()
    local showGhost = humanTurn() or opts.mode == "2p"
    if showGhost and not game:full(cursorCol) then
      drawDisc(cx, BY - 34, 20, turn, 0.85)
    end
    love.graphics.setColor(1, 1, 1)
    love.graphics.polygon("fill", cx - 9, BY - 12, cx + 9, BY - 12, cx, BY - 2)
    if hintCol then
      local hx = BX + (hintCol - 0.5) * CELL
      love.graphics.setColor(0.4, 1, 0.5)
      love.graphics.setLineWidth(3)
      love.graphics.rectangle("line", hx - CELL / 2 + 2, BY - 58, CELL - 4, 52)
      love.graphics.setLineWidth(1)
    end
  end
  drawBoard(BX, BY, CELL, game, false)
  drawPanel()
  if state == "pause" then
    love.graphics.setColor(0, 0, 0, 0.62)
    love.graphics.rectangle("fill", 0, 0, W, H)
    love.graphics.setColor(1, 1, 1)
    love.graphics.setFont(fonts.title)
    love.graphics.printf("Pausa", 0, 150, W, "center")
    love.graphics.setFont(fonts.mid)
    local lines = opts.mode == "lan"
      and "B seguir\nX rendirse\nY ofrecer tablas\nA salir al menú"
      or "B seguir\nA salir al menú\n(partida guardada)"
    love.graphics.printf(lines, 0, 210, W, "center")
  elseif state == "drawoffer" then
    love.graphics.setColor(0, 0, 0, 0.62)
    love.graphics.rectangle("fill", 0, 0, W, H)
    love.graphics.setColor(1, 1, 1)
    love.graphics.setFont(fonts.big)
    love.graphics.printf("Tu rival ofrece tablas", 0, 190, W, "center")
    love.graphics.setFont(fonts.mid)
    love.graphics.printf("A aceptar · B seguir jugando", 0, 235, W, "center")
  end
end
local function drawMenu()
  love.graphics.setFont(fonts.title)
  love.graphics.setColor(1, 1, 1)
  love.graphics.print("Cuatro en raya", 36, 22)
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.75, 0.78, 0.85)
  love.graphics.print("Contra la máquina, a dos o por LAN · Select+Start salir", 36, 64)
  love.graphics.setFont(fonts.mid)
  local y0, rowH = 98, 27
  for i, item in ipairs(menuItems) do
    local y = y0 + (i - 1) * rowH
    if i == menuSel then
      love.graphics.setColor(0.22, 0.34, 0.62)
      love.graphics.rectangle("fill", 28, y - 3, 372, 26, 6, 6)
      love.graphics.setColor(1, 1, 1)
    else
      love.graphics.setColor(0.82, 0.85, 0.92)
    end
    love.graphics.print(item.label, 40, y)
  end
  -- Vista previa del tablero con tema y fichas elegidos
  local demo = engine.fromMoves("r", "4354263")
  drawBoard(428, 150, 26, demo, true)
  love.graphics.setFont(fonts.tiny)
  love.graphics.setColor(0.65, 0.68, 0.78)
  love.graphics.printf("A elegir · L/R o cruceta cambiar\nCruceta arriba/abajo moverse",
    408, 330, 220, "center")
  if message ~= "" then
    love.graphics.setFont(fonts.small)
    love.graphics.setColor(1, 0.9, 0.6)
    love.graphics.print(message, 36, 452)
  end
end
local function drawLan()
  love.graphics.setFont(fonts.title)
  love.graphics.setColor(1, 1, 1)
  love.graphics.print(state == "lanwait" and "LAN: crear partida"
    or state == "ipedit" and "LAN: IP del rival" or "LAN: unirse", 36, 30)
  love.graphics.setFont(fonts.mid)
  if state == "lanwait" then
    love.graphics.print(lanStatus, 36, 110)
    if lanMyIp then
      love.graphics.print("Tu IP: " .. lanMyIp, 36, 150)
      love.graphics.setFont(fonts.small)
      love.graphics.setColor(0.75, 0.78, 0.85)
      love.graphics.print("La otra consola: LAN: unirse, misma Wi-Fi.\n"
        .. "Si no te encuentra, que meta tu IP a mano.", 36, 190)
    end
    love.graphics.setFont(fonts.small)
    love.graphics.setColor(1, 1, 1)
    love.graphics.print("B cancelar", 36, 430)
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
      rows[#rows + 1] = "Partida en " .. d.ip .. " (reloj " .. d.tc .. ")"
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
    love.graphics.print("Buscando partidas en tu Wi-Fi…"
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

function love.getStateForTest()
  return {
    state = state,
    menu = menuItems[menuSel] and menuItems[menuSel].label or nil,
    menuCount = #menuItems,
    mode = opts.mode, level = opts.level, tc = opts.tc,
    human = humanColor, starter = starter,
    turn = game and game:turn() or nil,
    moves = game and game:serialize() or "",
    history = game and #game.history or 0,
    winner = game and game.winner or nil,
    cursorCol = cursorCol,
    scoreR = score.r, scoreY = score.y, scoreDraw = score.draw,
    boardTheme = opts.boardTheme, pieceStyle = opts.pieceStyle,
    message = message, lanStatus = lanStatus,
  }
end
