-- engine.lua -- Motor de reglas de Diana (dardos), sin dependencia de LÖVE.
--
-- Compatible con Lua 5.1 / LuaJIT (LÖVE). No usa `love` ni ninguna librería:
-- solo la librería estándar. Toda la partida es estado serializable (tablas,
-- números, cadenas y booleanos; ninguna función dentro del estado), de modo
-- que se puede guardar/cargar tal cual y reenganchar con E.fromState().
--
-- API pública:
--   E.ORDER                      Orden estándar de sectores, desde arriba y en
--                                sentido horario: 20,1,18,4,...,5.
--   E.MODES                      Lista de modos (array) y a la vez mapa por id:
--                                E.MODES[1].id, E.MODES["cricket"].name, ...
--   E.scoreAt(x, y, R)           Impacto en coordenadas relativas al centro
--                                (x a la derecha, y hacia abajo, como en
--                                pantalla; R = radio del doble exterior).
--                                Devuelve {num, mult, points, label, bull}.
--   E.targetFor(num, mult)       x, y (con R=1) del centro de esa casilla.
--   E.parseHit("T20")            Cadena -> impacto (o nil, error).
--   E.newGame(mode, players, opts)
--                                players = {{kind="human"/"ai", seat=1,
--                                name=...}, ...}; opts = {doubleOut=true,
--                                rounds=n, maxRounds=n}.
--   game:applyDart(hit)          hit = resultado de scoreAt, o {num=20,
--                                mult=3}, o {x=.., y=.., R=..}, o "T20".
--                                Devuelve un evento (ver abajo) o nil, error
--                                si la partida terminó o el impacto no vale
--                                (en ese caso el estado no cambia).
--   E.aiTarget(game, playerIdx)  x, y, 1 : punto al que apuntar (R=1). La
--                                dispersión del tiro la pone quien llama.
--   E.checkoutHint(rem, darts[, doubleOut])
--                                Secuencia de impactos para cerrar `rem` con
--                                como mucho `darts` dardos (máx. 3), más la
--                                misma secuencia como texto ("T20 T20 DBULL"),
--                                o nil si no hay cierre posible.
--   E.fromState(state)           Reengancha el metatable a un estado cargado.
--
-- Estado de la partida (campos simples):
--   mode, players, current (índice del jugador en turno), round (desde 1),
--   dartInTurn (dardos ya tirados en este turno, 0..3), dartsLeft,
--   turnDarts (impactos del turno en curso), history (todos los dardos),
--   finished, winner (índice o nil), draw, doubleOut, maxRounds (o nil),
--   targetNumber (solo Shanghai: número de la ronda), lastEvent, totalDarts.
-- Cada jugador: kind, seat, name (si venía), score (significado según modo:
--   en 301/501 lo que queda; en cricket/countup/shanghai los puntos; en
--   reloj el progreso 0..21), remaining (301/501), points, marks (cricket,
--   claves "20".."15" y "25"), closedCount (cricket), progress y target
--   (reloj: siguiente número, 25 = bull, 0 = terminado), dartsThrown,
--   turnsPlayed.
--
-- Evento de applyDart: {player, round, dart, hit, label, points (del
--   impacto), scored (lo que suma de verdad en el modo: en reloj, pasos
--   avanzados), bust, shanghai, turnEnded, finished, winner, draw, message}.
--
-- Radios (fracción de R): bull interior <= 0.07 (50, cuenta como doble),
-- bull exterior <= 0.16 (25), triple 0.53..0.62, doble 0.94..1.00, fuera
-- si r > 1. Los bordes pertenecen a la casilla de dentro (salvo el borde
-- entre sectores, que pertenece al sector siguiente en sentido horario).

local E = {}

E.VERSION = "1.0"

-- Orden estándar desde arriba, en sentido horario.
E.ORDER = { 20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5 }

-- Números del cricket, de mayor a menor (25 = bull).
E.CRICKET = { 20, 19, 18, 17, 16, 15, 25 }

-- Modos: array en orden de menú y mapa por id a la vez.
E.MODES = {
  { id = "301",     name = "301",     description = "Baja de 301 a cero exacto." },
  { id = "501",     name = "501",     description = "Baja de 501 a cero exacto." },
  { id = "cricket", name = "Cricket", description = "Cierra 20-15 y el bull; los excesos puntúan." },
  { id = "countup", name = "Count Up", description = "Suma todo lo que puedas en 8 rondas.", rounds = 8 },
  { id = "shanghai", name = "Shanghai", description = "Cada ronda un número (1-7); simple+doble+triple gana al instante.", rounds = 7 },
  { id = "reloj",   name = "Reloj",   description = "Del 1 al 20 y el bull, en orden; doble y triple avanzan más." },
}
for i = 1, #E.MODES do E.MODES[E.MODES[i].id] = E.MODES[i] end

local MODE_ALIASES = {
  ["301"] = "301", ["501"] = "501",
  cricket = "cricket",
  countup = "countup", ["count-up"] = "countup", count_up = "countup",
  shanghai = "shanghai",
  reloj = "reloj", clock = "reloj", aroundtheclock = "reloj",
  ["around-the-clock"] = "reloj",
}

local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local EPS = 1e-9

local sectorOf = {} -- número -> posición 1..20 en ORDER
for i = 1, #E.ORDER do sectorOf[E.ORDER[i]] = i end

local function labelFor(num, mult)
  if num == 0 then return "MISS" end
  if num == 25 then return mult == 2 and "DBULL" or "BULL" end
  if mult == 3 then return "T" .. num end
  if mult == 2 then return "D" .. num end
  return tostring(num)
end

local function makeHit(num, mult)
  return {
    num = num,
    mult = mult,
    points = num * mult,
    label = labelFor(num, mult),
    bull = (num == 25),
  }
end

local function copyHit(hit)
  return {
    num = hit.num, mult = hit.mult, points = hit.points,
    label = hit.label, bull = hit.bull,
  }
end

----------------------------------------------------------------------
-- Geometría de la diana
----------------------------------------------------------------------

--- Impacto en (x, y) relativo al centro, con radio exterior R (defecto 1).
-- y crece hacia abajo (pantalla): el 20 está en (0, -R).
function E.scoreAt(x, y, R)
  R = R or 1
  if type(x) ~= "number" or type(y) ~= "number" or type(R) ~= "number" or R <= 0 then
    error("scoreAt: se esperaba scoreAt(x, y, R) con R > 0", 2)
  end
  local r = math.sqrt(x * x + y * y) / R
  if r > 1 + EPS then return makeHit(0, 0) end
  if r <= 0.07 + EPS then return makeHit(25, 2) end
  if r <= 0.16 + EPS then return makeHit(25, 1) end
  -- Ángulo desde arriba, en sentido horario, en grados 0..360.
  local deg = atan2(x, -y) * 180 / math.pi
  if deg < 0 then deg = deg + 360 end
  local idx = math.floor((deg + 9 + 1e-7) / 18) % 20 + 1
  local num = E.ORDER[idx]
  if r >= 0.53 - EPS and r <= 0.62 + EPS then return makeHit(num, 3) end
  if r >= 0.94 - EPS then return makeHit(num, 2) end
  return makeHit(num, 1)
end

--- Centro de la casilla (num, mult) con R = 1. El simple se apunta a la
-- zona ancha entre triple y doble; el bull simple, al anillo exterior.
function E.targetFor(num, mult)
  mult = mult or 1
  if num == 25 then
    if mult == 2 then return 0, 0 end
    return 0, 0.115
  end
  if num == 0 then return 0, -1.2 end -- fuera, por arriba
  local idx = sectorOf[num]
  if not idx then error("targetFor: número no válido: " .. tostring(num), 2) end
  local r = 0.78
  if mult == 3 then r = 0.575 elseif mult == 2 then r = 0.97 end
  local a = (idx - 1) * 18 * math.pi / 180 -- desde arriba, horario
  return r * math.sin(a), -r * math.cos(a)
end

--- "T20", "D16", "20", "S5", "BULL", "DBULL", "MISS" -> impacto o nil, error.
function E.parseHit(s)
  if type(s) ~= "string" then return nil, "impacto no válido" end
  local t = s:match("^%s*(.-)%s*$"):upper()
  if t == "MISS" or t == "FUERA" or t == "0" then return makeHit(0, 0) end
  if t == "BULL" or t == "SBULL" or t == "25" then return makeHit(25, 1) end
  if t == "DBULL" or t == "BULLSEYE" or t == "50" then return makeHit(25, 2) end
  local prefix, digits = t:match("^([SDT]?)(%d+)$")
  if not digits then return nil, "impacto no válido: " .. s end
  local num = tonumber(digits)
  if num < 1 or num > 20 then return nil, "número fuera de la diana: " .. s end
  local mult = 1
  if prefix == "D" then mult = 2 elseif prefix == "T" then mult = 3 end
  return makeHit(num, mult)
end

-- Normaliza cualquier forma de impacto aceptada; nil, error si no vale.
local function normalizeHit(hit)
  if type(hit) == "string" then return E.parseHit(hit) end
  if type(hit) ~= "table" then return nil, "impacto no válido" end
  if hit.x ~= nil and hit.y ~= nil then
    local ok, res = pcall(E.scoreAt, hit.x, hit.y, hit.R or hit.r or 1)
    if ok then return res end
    return nil, "coordenadas de impacto no válidas"
  end
  local num, mult = hit.num, hit.mult
  if num == nil and hit.bull then num = 25 end
  if num == 0 then return makeHit(0, 0) end
  if num == 25 then
    mult = mult or 1
    if mult ~= 1 and mult ~= 2 then return nil, "el bull solo admite mult 1 o 2" end
    return makeHit(25, mult)
  end
  if type(num) ~= "number" or num < 1 or num > 20 or num ~= math.floor(num) then
    return nil, "número de impacto no válido: " .. tostring(hit.num)
  end
  mult = mult or 1
  if mult ~= 1 and mult ~= 2 and mult ~= 3 then
    return nil, "multiplicador no válido: " .. tostring(hit.mult)
  end
  return makeHit(num, mult)
end

----------------------------------------------------------------------
-- Cierres (checkout)
----------------------------------------------------------------------

-- Todos los impactos que puntúan, en orden de preferencia como preparación.
local ALL_DARTS = {}
for n = 20, 1, -1 do ALL_DARTS[#ALL_DARTS + 1] = makeHit(n, 3) end
for n = 20, 1, -1 do ALL_DARTS[#ALL_DARTS + 1] = makeHit(n, 2) end
for n = 20, 1, -1 do ALL_DARTS[#ALL_DARTS + 1] = makeHit(n, 1) end
ALL_DARTS[#ALL_DARTS + 1] = makeHit(25, 2)
ALL_DARTS[#ALL_DARTS + 1] = makeHit(25, 1)

-- Preferencia del dardo final: bull y dobles "buenos" primero en la práctica.
local function finalBonus(hit)
  if hit.num == 25 and hit.mult == 2 then return 60 end
  if hit.mult == 2 then
    local good = { [20] = 55, [16] = 50, [18] = 45, [12] = 40, [10] = 35,
                   [8] = 30, [6] = 25, [4] = 20, [2] = 5, [1] = 0 }
    return good[hit.num] or hit.num
  end
  if hit.mult == 3 then return 30 + hit.num end
  return hit.points
end

-- Bonus/malus del dardo de preparación: triple bien, doble mal (se desperdicia).
local function setupBonus(hit)
  if hit.mult == 3 then return 10 end
  if hit.num == 25 and hit.mult == 2 then return -5 end
  if hit.mult == 2 then return -15 end
  return 0
end

local checkoutCache = {}

local function searchCheckout(rem, darts, doubleOut)
  -- Busca con el menor número de dardos posible; entre los de ese tamaño,
  -- el de mejor puntuación (preparación alta + buen doble final).
  for k = 1, darts do
    local best, bestScore = nil, -math.huge
    local seq = {}
    local function rec(remaining, left, setupPoints, bonus)
      if left == 1 then
        for i = 1, #ALL_DARTS do
          local d = ALL_DARTS[i]
          if d.points == remaining and (not doubleOut or d.mult == 2) then
            local score = setupPoints + bonus + 2 * finalBonus(d)
            if score > bestScore then
              bestScore = score
              seq[k] = d
              best = {}
              for j = 1, k do best[j] = seq[j] end
            end
          end
        end
        return
      end
      -- Máximo cerrable con los dardos que quedan tras este.
      local maxAfter = doubleOut and ((left - 2) * 60 + 50) or ((left - 1) * 60)
      for i = 1, #ALL_DARTS do
        local d = ALL_DARTS[i]
        local rest = remaining - d.points
        if rest >= (doubleOut and 2 or 1) and rest <= maxAfter then
          seq[k - left + 1] = d
          rec(rest, left - 1, setupPoints + d.points, bonus + setupBonus(d))
        end
      end
    end
    rec(rem, k, 0, 0)
    if best then return best end
  end
  return nil
end

--- Cierre de `rem` con como mucho `darts` dardos (1..3; más se recorta a 3).
-- doubleOut por defecto true. Devuelve la secuencia (tabla de impactos) y su
-- texto, o nil si es imposible (p. ej. los bogey 159, 162, 163, 165, 166,
-- 168 y 169 con 3 dardos y double out).
function E.checkoutHint(rem, darts, doubleOut)
  if type(rem) ~= "number" or rem <= 0 or rem ~= math.floor(rem) then return nil end
  darts = math.floor(darts or 3)
  if darts <= 0 then return nil end
  if darts > 3 then darts = 3 end
  if doubleOut == nil then doubleOut = true end
  local key = rem .. "|" .. darts .. "|" .. tostring(doubleOut)
  local cached = checkoutCache[key]
  if cached == nil then
    cached = searchCheckout(rem, darts, doubleOut) or false
    checkoutCache[key] = cached
  end
  if not cached then return nil end
  local seq, labels = {}, {}
  for i = 1, #cached do
    seq[i] = copyHit(cached[i])
    labels[i] = cached[i].label
  end
  return seq, table.concat(labels, " ")
end

----------------------------------------------------------------------
-- Partida
----------------------------------------------------------------------

local Game = {}
local GameMT = { __index = Game }

local function shanghaiTarget(round)
  return (round - 1) % 7 + 1
end

local function newPlayer(spec, idx, mode)
  local p = {
    kind = spec.kind or "human",
    seat = spec.seat or idx,
    score = 0,
    points = 0,
    marks = {},
    closedCount = 0,
    progress = 0,
    target = 0,
    dartsThrown = 0,
    turnsPlayed = 0,
  }
  if spec.name ~= nil then p.name = spec.name end
  if mode == "301" or mode == "501" then
    p.remaining = tonumber(mode)
    p.score = p.remaining
  elseif mode == "cricket" then
    for i = 1, #E.CRICKET do p.marks[tostring(E.CRICKET[i])] = 0 end
  elseif mode == "reloj" then
    p.target = 1
  end
  return p
end

--- Crea una partida. mode: id de E.MODES (se aceptan alias como "clock").
-- players: lista de {kind=..., seat=..., name=...} (si es nil, dos humanos).
-- opts: doubleOut (defecto true, solo 301/501), rounds (countup/shanghai),
-- maxRounds (tope de rondas en cualquier modo; al llegar se decide por la
-- clasificación del modo y puede haber empate).
function E.newGame(mode, players, opts)
  local id = MODE_ALIASES[tostring(mode):lower()]
  if not id then error("newGame: modo desconocido: " .. tostring(mode), 2) end
  if players == nil then
    players = { { kind = "human", seat = 1 }, { kind = "human", seat = 2 } }
  end
  if type(players) ~= "table" or #players == 0 then
    error("newGame: hace falta al menos un jugador", 2)
  end
  opts = opts or {}

  local maxRounds = opts.maxRounds or opts.rounds
  if id == "countup" and not maxRounds then maxRounds = 8 end
  if id == "shanghai" and not maxRounds then maxRounds = 7 end
  if maxRounds ~= nil then
    maxRounds = math.floor(maxRounds)
    if maxRounds < 1 then error("newGame: rounds/maxRounds debe ser >= 1", 2) end
  end

  local game = {
    mode = id,
    players = {},
    current = 1,
    round = 1,
    dartInTurn = 0,
    dartsLeft = 3,
    turnDarts = {},
    history = {},
    finished = false,
    draw = false,
    doubleOut = not (opts.doubleOut == false or opts.double_out == false),
    maxRounds = maxRounds,
    rounds = maxRounds,
    totalDarts = 0,
    turnPoints = 0, -- puntos del turno en curso (301/501, para el bust)
  }
  for i = 1, #players do
    game.players[i] = newPlayer(players[i] or {}, i, id)
  end
  if id == "301" or id == "501" then
    game.turnStartRemaining = game.players[1].remaining
  end
  if id == "shanghai" then game.targetNumber = shanghaiTarget(1) end
  return setmetatable(game, GameMT)
end

--- Reengancha los métodos a un estado deserializado (modifica y devuelve la
-- misma tabla).
function E.fromState(state)
  return setmetatable(state, GameMT)
end

-- Decide por clasificación al agotarse las rondas. Puede haber empate.
local function finishByStandings(game)
  local function key(p)
    if game.mode == "301" or game.mode == "501" then
      return -p.remaining, p.points
    elseif game.mode == "cricket" then
      local total = 0
      for i = 1, #E.CRICKET do total = total + (p.marks[tostring(E.CRICKET[i])] or 0) end
      return p.closedCount * 100000 + p.points, total
    elseif game.mode == "reloj" then
      return p.progress, p.dartsThrown * -1
    end
    return p.score, 0
  end
  local bestIdx, bestA, bestB, tied = nil, -math.huge, -math.huge, false
  for i = 1, #game.players do
    local a, b = key(game.players[i])
    if a > bestA or (a == bestA and b > bestB) then
      bestIdx, bestA, bestB, tied = i, a, b, false
    elseif a == bestA and b == bestB then
      tied = true
    end
  end
  game.finished = true
  if tied then
    game.draw = true
    game.winner = nil
  else
    game.winner = bestIdx
  end
end

-- Cierra el turno: pasa al siguiente jugador y, si tocaba, de ronda.
local function endTurn(game, event)
  event.turnEnded = true
  game.players[game.current].turnsPlayed =
    game.players[game.current].turnsPlayed + 1
  game.turnDarts = {}
  game.dartInTurn = 0
  game.dartsLeft = 3
  game.turnPoints = 0
  local nxt = game.current + 1
  if nxt > #game.players then
    nxt = 1
    if game.maxRounds and game.round >= game.maxRounds then
      game.current = nxt
      finishByStandings(game)
      event.finished = true
      event.winner = game.winner
      event.draw = game.draw
      if event.message == "" then
        event.message = game.draw and "Empate" or "Fin de la partida"
      end
      return
    end
    game.round = game.round + 1
  end
  game.current = nxt
  if game.mode == "301" or game.mode == "501" then
    game.turnStartRemaining = game.players[nxt].remaining
  end
  if game.mode == "shanghai" then
    game.targetNumber = shanghaiTarget(game.round)
  end
end

local CRICKET_SET = {}
for i = 1, #E.CRICKET do CRICKET_SET[E.CRICKET[i]] = true end

--- Aplica un dardo del jugador en turno. Ver cabecera para formas de `hit`
-- y campos del evento devuelto.
function Game:applyDart(hitInput)
  if self.finished then return nil, "la partida ya ha terminado" end
  local hit, err = normalizeHit(hitInput)
  if not hit then return nil, err end

  local idx = self.current
  local p = self.players[idx]
  local event = {
    player = idx,
    round = self.round,
    dart = self.dartInTurn + 1,
    hit = copyHit(hit),
    label = hit.label,
    points = hit.points,
    scored = 0,
    bust = false,
    shanghai = false,
    turnEnded = false,
    finished = false,
    draw = false,
    message = "",
  }
  local instantWin = false
  local forceTurnEnd = false

  if self.mode == "301" or self.mode == "501" then
    local newRem = p.remaining - hit.points
    local bust = newRem < 0
      or (self.doubleOut and newRem == 1)
      or (self.doubleOut and newRem == 0 and hit.mult ~= 2)
    if bust then
      -- Bust: se anula todo el turno y se pierden los dardos que queden.
      event.bust = true
      forceTurnEnd = true
      p.points = p.points - self.turnPoints
      p.remaining = self.turnStartRemaining
      p.score = p.remaining
      event.message = "Bust: vuelta a " .. p.remaining
    elseif newRem == 0 then
      event.scored = hit.points
      p.points = p.points + hit.points
      p.remaining = 0
      p.score = 0
      instantWin = true
      event.message = "¡Cierre con " .. hit.label .. "!"
    else
      event.scored = hit.points
      self.turnPoints = self.turnPoints + hit.points
      p.points = p.points + hit.points
      p.remaining = newRem
      p.score = newRem
    end

  elseif self.mode == "cricket" then
    if CRICKET_SET[hit.num] then
      local k = tostring(hit.num)
      local before = p.marks[k] or 0
      local excess = math.min(hit.mult, math.max(0, before + hit.mult - 3))
      p.marks[k] = math.min(3, before + hit.mult)
      event.marks = math.min(hit.mult, math.max(0, 3 - before))
      if excess > 0 then
        -- Puntúa si algún rival aún no ha cerrado ese número (en solitario,
        -- puntúa siempre: es modo práctica).
        local someoneOpen = #self.players == 1
        for i = 1, #self.players do
          if i ~= idx and (self.players[i].marks[k] or 0) < 3 then
            someoneOpen = true
          end
        end
        if someoneOpen then event.scored = excess * hit.num end
      end
      p.points = p.points + event.scored
      p.score = p.points
      local closed = 0
      for i = 1, #E.CRICKET do
        if (p.marks[tostring(E.CRICKET[i])] or 0) >= 3 then closed = closed + 1 end
      end
      p.closedCount = closed
      if closed == #E.CRICKET then
        local bestOther = -1
        for i = 1, #self.players do
          if i ~= idx and self.players[i].points > bestOther then
            bestOther = self.players[i].points
          end
        end
        if p.points >= bestOther then
          instantWin = true
          event.message = "¡Cricket cerrado!"
        end
      end
    end

  elseif self.mode == "countup" then
    event.scored = hit.points
    p.points = p.points + hit.points
    p.score = p.points

  elseif self.mode == "shanghai" then
    local target = shanghaiTarget(self.round)
    self.targetNumber = target
    if hit.num == target then
      event.scored = hit.points
      p.points = p.points + hit.points
      p.score = p.points
      -- Shanghai: simple + doble + triple del número, en el mismo turno.
      local seen = { [hit.mult] = true }
      for i = 1, #self.turnDarts do
        local d = self.turnDarts[i]
        if d.num == target then seen[d.mult] = true end
      end
      if seen[1] and seen[2] and seen[3] then
        instantWin = true
        event.shanghai = true
        event.message = "¡Shanghai de " .. target .. "!"
      end
    end

  elseif self.mode == "reloj" then
    if hit.num == p.target and p.target ~= 0 then
      local steps = hit.mult -- doble avanza 2, triple 3, bull interior 2
      p.progress = math.min(21, p.progress + steps)
      event.scored = steps
      if p.progress >= 21 then
        p.target = 0
        instantWin = true
        event.message = "¡Reloj completado!"
      elseif p.progress == 20 then
        p.target = 25
      else
        p.target = p.progress + 1
      end
      p.score = p.progress
    end
  end

  -- Registro del dardo (estado simple, sin funciones).
  p.dartsThrown = p.dartsThrown + 1
  self.totalDarts = self.totalDarts + 1
  self.dartInTurn = self.dartInTurn + 1
  self.dartsLeft = 3 - self.dartInTurn
  local record = copyHit(hit)
  record.scored = event.scored
  self.turnDarts[#self.turnDarts + 1] = record
  self.history[#self.history + 1] = {
    player = idx, round = self.round, dart = event.dart,
    num = hit.num, mult = hit.mult, points = hit.points, label = hit.label,
    bull = hit.bull, scored = event.scored,
    bust = event.bust, shanghai = event.shanghai,
  }

  if instantWin then
    self.finished = true
    self.winner = idx
    self.draw = false
    p.turnsPlayed = p.turnsPlayed + 1
    event.turnEnded = true
    event.finished = true
    event.winner = idx
  elseif forceTurnEnd or self.dartInTurn >= 3 then
    endTurn(self, event)
  end

  if event.message == "" then event.message = hit.label end
  event.winner = event.winner or self.winner
  event.draw = self.draw
  -- Copia simple del último evento (el devuelto puede tocarlo quien llama).
  self.lastEvent = {
    player = event.player, round = event.round, dart = event.dart,
    label = event.label, points = event.points, scored = event.scored,
    bust = event.bust, shanghai = event.shanghai,
    turnEnded = event.turnEnded, finished = event.finished,
    winner = event.winner, draw = event.draw, message = event.message,
  }
  return event
end

----------------------------------------------------------------------
-- Objetivo para la IA
----------------------------------------------------------------------

local BOGEY = { [159] = true, [162] = true, [163] = true, [165] = true,
                [166] = true, [168] = true, [169] = true }

--- Punto al que apuntar para el jugador `playerIdx` (defecto: el de turno).
-- Devuelve x, y, 1 (coordenadas con R=1, listas para scoreAt con dispersión).
function E.aiTarget(game, playerIdx)
  local idx = playerIdx or game.current
  local p = game.players[idx]
  if not p then error("aiTarget: jugador no válido: " .. tostring(playerIdx), 2) end
  local dartsLeft = (idx == game.current) and math.max(1, game.dartsLeft) or 3
  local num, mult = 20, 3

  if game.mode == "301" or game.mode == "501" then
    local rem = p.remaining
    local hint = E.checkoutHint(rem, dartsLeft, game.doubleOut)
    if hint then
      num, mult = hint[1].num, hint[1].mult
    elseif rem > 60 then
      -- T20 salvo que deje 1 o un bogey para los dardos que quedan.
      if rem - 60 == 1 or (dartsLeft > 1 and BOGEY[rem - 60]) then
        num, mult = 19, 3
      else
        num, mult = 20, 3
      end
    elseif rem > 40 then
      num, mult = rem - 40, 1 -- dejar 40 (D20)
    elseif rem == 40 then
      num, mult = 20, 2
    elseif rem >= 2 then
      if rem % 2 == 0 then num, mult = rem / 2, 2
      else num, mult = 1, 1 end -- dejar un doble par
    else
      num, mult = 25, 2
    end

  elseif game.mode == "cricket" then
    num, mult = 25, 2
    local found = false
    for i = 1, #E.CRICKET do
      local n = E.CRICKET[i]
      if (p.marks[tostring(n)] or 0) < 3 then
        num, mult, found = n, (n == 25 and 2 or 3), true
        break
      end
    end
    if not found then
      -- Todo cerrado pero por detrás en puntos: puntuar donde el rival abra.
      for i = 1, #E.CRICKET do
        local n = E.CRICKET[i]
        for j = 1, #game.players do
          if j ~= idx and (game.players[j].marks[tostring(n)] or 0) < 3 then
            num, mult = n, (n == 25 and 2 or 3)
            found = true
            break
          end
        end
        if found then break end
      end
    end

  elseif game.mode == "countup" then
    num, mult = 20, 3

  elseif game.mode == "shanghai" then
    num, mult = shanghaiTarget(game.round), 3

  elseif game.mode == "reloj" then
    if p.target == 25 then num, mult = 25, 2
    elseif p.target >= 1 and p.target <= 20 then num, mult = p.target, 3
    else num, mult = 25, 2 end
  end

  local x, y = E.targetFor(num, mult)
  return x, y, 1
end

return E
