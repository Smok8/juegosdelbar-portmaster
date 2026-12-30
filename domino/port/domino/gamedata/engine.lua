-- Dominó español por parejas: motor puro (sin LÖVE).
-- Juego doble-seis de 28 fichas, cuatro jugadores en dos parejas
-- (asientos 1+3 contra 2+4), siete fichas por jugador y sin robo.
-- La primera mano la abre quien tenga el doble seis, poniéndolo;
-- en las siguientes abre por turno el siguiente asiento, con la
-- ficha que quiera. Quien no puede poner, pasa. La mano acaba por
-- dominó (un jugador se queda sin fichas) o por cierre/tranque
-- (cuatro pases seguidos: nadie puede poner). La pareja ganadora
-- se apunta los puntos de las fichas que les quedan a los rivales;
-- en el cierre gana la pareja con menos puntos en la mano y, si
-- hay empate, nadie suma.
local M = {}

M.LEVELS = {
  facil   = { label = "Fácil" },
  medio   = { label = "Medio" },
  dificil = { label = "Difícil" },
}
M.LEVEL_ORDER = { "facil", "medio", "dificil" }

local function copyTile(t) return { a = t.a, b = t.b } end
M.copyTile = copyTile

function M.tile(a, b)
  if a > b then a, b = b, a end
  return { a = a, b = b }
end
function M.key(t)
  local a, b = t.a, t.b
  if a > b then a, b = b, a end
  return a .. "-" .. b
end
function M.points(t) return t.a + t.b end
function M.isDouble(t) return t.a == t.b end
function M.sameTile(x, y) return M.key(x) == M.key(y) end

function M.parseTile(s)
  if type(s) ~= "string" then return nil end
  local a, b = s:match("^([0-6])([0-6])$")
  if not a then return nil end
  return M.tile(tonumber(a), tonumber(b))
end
function M.tileString(t)
  -- Notación de mesa: mitad mayor primero ("65", no "56").
  local a, b = t.a, t.b
  if a < b then a, b = b, a end
  return a .. b
end
-- Ficha orientada en la cadena: "ab" tal cual, sin ordenar.
function M.orientedString(t) return t.a .. t.b end
function M.parseOriented(s)
  if type(s) ~= "string" then return nil end
  local a, b = s:match("^([0-6])([0-6])$")
  if not a then return nil end
  return { a = tonumber(a), b = tonumber(b) }
end

function M.newDeck()
  local deck = {}
  for a = 0, 6 do
    for b = a, 6 do deck[#deck + 1] = { a = a, b = b } end
  end
  return deck
end

function M.shuffle(deck, rng)
  rng = rng or math.random
  for i = #deck, 2, -1 do
    local j = math.floor(rng() * i) + 1
    if j > i then j = i end
    deck[i], deck[j] = deck[j], deck[i]
  end
  return deck
end

local function sortHand(hand)
  table.sort(hand, function(x, y)
    local px, py = M.points(x), M.points(y)
    if px ~= py then return px > py end
    return M.key(x) > M.key(y)
  end)
  return hand
end
M.sortHand = sortHand

-- Reparte las 28 fichas: 7 a cada asiento. deckOrder opcional es
-- una lista de 28 fichas en orden de reparto (para pruebas).
function M.deal(rng, deckOrder)
  local deck
  if deckOrder then
    deck = {}
    for i, t in ipairs(deckOrder) do deck[i] = M.tile(t.a, t.b) end
  else
    deck = M.shuffle(M.newDeck(), rng)
  end
  local hands = { {}, {}, {}, {} }
  for seat = 1, 4 do
    for i = 1, 7 do
      hands[seat][i] = deck[(seat - 1) * 7 + i]
    end
    sortHand(hands[seat])
  end
  return hands
end

function M.teamOf(seat) return (seat % 2 == 1) and 1 or 2 end
function M.partnerOf(seat) return (seat + 1) % 4 + 1 end
function M.nextSeat(seat) return seat % 4 + 1 end

function M.handPoints(hand)
  local total = 0
  for _, t in ipairs(hand or {}) do total = total + M.points(t) end
  return total
end

function M.findTile(hand, tile)
  for i, t in ipairs(hand or {}) do
    if M.sameTile(t, tile) then return i end
  end
  return nil
end

function M.removeTile(hand, tile)
  local i = M.findTile(hand, tile)
  if not i then return nil end
  return table.remove(hand, i)
end

-- Extremos abiertos de la cadena (fichas orientadas de izquierda a
-- derecha). Cadena vacía: nil, nil.
function M.ends(board)
  if not board or #board == 0 then return nil, nil end
  return board[1].a, board[#board].b
end

-- Jugadas legales de una mano. forced (ficha) obliga a salir con
-- ella (doble seis en la primera mano). Cada jugada:
-- { tile=ficha, side="L"|"R"|"C", index=posición en la mano }
-- "C" es la salida al centro con la cadena vacía.
function M.legalMoves(hand, board, forced)
  local moves = {}
  local left, right = M.ends(board)
  for i, t in ipairs(hand or {}) do
    if forced then
      if M.sameTile(t, forced) then
        moves[#moves + 1] = { tile = t, side = "C", index = i }
      end
    elseif not left then
      moves[#moves + 1] = { tile = t, side = "C", index = i }
    else
      if t.a == left or t.b == left then
        moves[#moves + 1] = { tile = t, side = "L", index = i }
      end
      if right ~= left and (t.a == right or t.b == right) then
        moves[#moves + 1] = { tile = t, side = "R", index = i }
      elseif right == left and (t.a == right or t.b == right)
        and not (t.a == left or t.b == left) then
        moves[#moves + 1] = { tile = t, side = "R", index = i }
      end
    end
  end
  return moves
end

function M.canPlay(hand, board, forced)
  return #M.legalMoves(hand, board, forced) > 0
end

-- Coloca una ficha en un extremo y devuelve la ficha orientada.
-- No toca la mano; el llamante la retira. Devuelve nil si no encaja.
function M.place(board, tile, side)
  local left, right = M.ends(board)
  if not left then
    local oriented = copyTile(tile)
    board[1] = oriented
    return oriented
  end
  if side == "L" then
    if tile.b == left then
      local oriented = { a = tile.a, b = tile.b }
      table.insert(board, 1, oriented)
      return oriented
    elseif tile.a == left then
      local oriented = { a = tile.b, b = tile.a }
      table.insert(board, 1, oriented)
      return oriented
    end
    return nil
  elseif side == "R" then
    if tile.a == right then
      local oriented = { a = tile.a, b = tile.b }
      board[#board + 1] = oriented
      return oriented
    elseif tile.b == right then
      local oriented = { a = tile.b, b = tile.a }
      board[#board + 1] = oriented
      return oriented
    end
    return nil
  end
  return nil
end

function M.boardCopy(board)
  local out = {}
  for i, t in ipairs(board or {}) do out[i] = copyTile(t) end
  return out
end

function M.handCopy(hand)
  local out = {}
  for i, t in ipairs(hand or {}) do out[i] = copyTile(t) end
  return out
end

-- ¿Nadie puede poner? (cierre ya consumado sobre la mesa)
function M.isClosed(hands, board)
  for seat = 1, 4 do
    if M.canPlay(hands[seat], board) then return false end
  end
  return true
end

-- Puntos de cada pareja en la mano.
function M.teamHandPoints(hands)
  return {
    M.handPoints(hands[1]) + M.handPoints(hands[3]),
    M.handPoints(hands[2]) + M.handPoints(hands[4]),
  }
end

-- Resultado de una mano terminada.
-- kind: "domino" (winnerSeat se quedó sin fichas) o "cierre".
-- Devuelve { winnerTeam=1|2|nil, points=n, totals={a,b} }.
-- La pareja ganadora suma los puntos que quedan a los rivales.
function M.scoreHand(hands, kind, winnerSeat)
  local totals = M.teamHandPoints(hands)
  if kind == "domino" then
    local team = M.teamOf(winnerSeat)
    return { winnerTeam = team, points = totals[3 - team],
      totals = totals }
  end
  if totals[1] == totals[2] then
    return { winnerTeam = nil, points = 0, totals = totals }
  end
  local team = totals[1] < totals[2] and 1 or 2
  return { winnerTeam = team, points = totals[3 - team],
    totals = totals }
end

-- Serialización ------------------------------------------------------
function M.handToString(hand)
  local parts = {}
  for i, t in ipairs(hand or {}) do parts[i] = M.tileString(t) end
  return #parts > 0 and table.concat(parts, "-") or "-"
end
function M.handFromString(s)
  if s == "-" or s == "" or s == nil then return {} end
  local hand = {}
  for part in tostring(s):gmatch("[^-]+") do
    local t = M.parseTile(part)
    if not t then return nil end
    hand[#hand + 1] = t
  end
  return hand
end
function M.boardToString(board)
  local parts = {}
  for i, t in ipairs(board or {}) do parts[i] = M.orientedString(t) end
  return #parts > 0 and table.concat(parts, "-") or "-"
end
function M.boardFromString(s)
  if s == "-" or s == "" or s == nil then return {} end
  local board = {}
  for part in tostring(s):gmatch("[^-]+") do
    local t = M.parseOriented(part)
    if not t then return nil end
    board[#board + 1] = t
  end
  -- La cadena tiene que encajar ficha a ficha.
  for i = 2, #board do
    if board[i - 1].b ~= board[i].a then return nil end
  end
  return board
end

-- IA -----------------------------------------------------------------
-- Información pública que usa la IA (nunca manos ajenas reales):
-- su mano, la cadena, cuántas fichas quedan a cada asiento y los
-- fallos conocidos por los pases (voids[seat][valor]=true: ese
-- jugador pasó con ese extremo abierto, luego no tiene ese palo).
local function suitCounts(hand)
  local c = { [0] = 0, 0, 0, 0, 0, 0, 0 }
  for _, t in ipairs(hand) do
    c[t.a] = c[t.a] + 1
    if t.b ~= t.a then c[t.b] = c[t.b] + 1 end
  end
  return c
end

local function unseenTiles(ctx)
  local seen = {}
  for _, t in ipairs(ctx.hand) do seen[M.key(t)] = true end
  for _, t in ipairs(ctx.board) do seen[M.key(t)] = true end
  local out = {}
  for _, t in ipairs(M.newDeck()) do
    if not seen[M.key(t)] then out[#out + 1] = t end
  end
  return out
end

-- Probabilidad aproximada de que un asiento tenga alguna ficha del
-- palo v, con la información pública (fallos y fichas sin ver).
local function probHasSuit(ctx, seat, v, unseen)
  if ctx.voids and ctx.voids[seat] and ctx.voids[seat][v] then
    return 0
  end
  local count = ctx.counts and ctx.counts[seat] or 0
  if count <= 0 then return 0 end
  local withSuit, total = 0, #unseen
  for _, t in ipairs(unseen) do
    if t.a == v or t.b == v then withSuit = withSuit + 1 end
  end
  if total == 0 or withSuit == 0 then return 0 end
  -- Sin reemplazo: 1 - C(total-withSuit, count)/C(total, count)
  local miss = 1
  for i = 0, count - 1 do
    if total - withSuit - i <= 0 then miss = 0 break end
    miss = miss * (total - withSuit - i) / (total - i)
  end
  return 1 - miss
end

-- Valor heurístico de una jugada (mayor, mejor). Sin trampas:
-- solo mano propia e información pública.
local function heuristic(ctx, move, unseen)
  local seat = ctx.seat
  local hand = ctx.hand
  local tile = move.tile
  local score = 0
  -- Soltar puntos: quedarse con fichas gordas castiga en el cierre.
  score = score + M.points(tile) * 1.15
  if #hand == 1 then return 10000 end -- dominó
  -- Mano que quedaría.
  local rest = {}
  for _, t in ipairs(hand) do
    if not M.sameTile(t, tile) then rest[#rest + 1] = t end
  end
  local restSuits = suitCounts(rest)
  -- Cadena resultante y extremos nuevos.
  local board = M.boardCopy(ctx.board)
  M.place(board, tile, move.side)
  local left, right = M.ends(board)
  -- Poder seguir jugando: fichas propias que encajan en los extremos.
  local follow = 0
  for _, t in ipairs(rest) do
    if t.a == left or t.b == left or t.a == right or t.b == right then
      follow = follow + 1
    end
  end
  score = score + follow * 2.2
  -- Diversidad de palos en la mano: no quedarse a un solo palo.
  local diversity = 0
  for v = 0, 6 do if restSuits[v] > 0 then diversity = diversity + 1 end end
  score = score + diversity * 1.1
  -- Dobles: soltarlos pronto evita que se queden ahorcados; el
  -- doble de un palo escaso en la mano es un riesgo.
  if M.isDouble(tile) then score = score + 2.5 + tile.a * 0.35 end
  for _, t in ipairs(rest) do
    if M.isDouble(t) and restSuits[t.a] <= 1 then
      score = score - 2.0 - t.a * 0.3
    end
  end
  -- Salida: abrir por el palo fuerte de la mano.
  if #ctx.board == 0 then
    local suits = suitCounts(hand)
    score = score + (suits[tile.a] + suits[tile.b]) * 1.6
  end
  -- Pareja y rivales: dejar extremos que el compañero pueda
  -- aprovechar y que los rivales (sobre todo el siguiente) no.
  local partner = M.partnerOf(seat)
  local nextRival = M.nextSeat(seat)
  local otherRival = M.partnerOf(nextRival)
  local function endValue(v)
    local pPartner = probHasSuit(ctx, partner, v, unseen)
    local pNext = probHasSuit(ctx, nextRival, v, unseen)
    local pOther = probHasSuit(ctx, otherRival, v, unseen)
    return pPartner * 5.0 - pNext * 5.5 - pOther * 2.5
  end
  score = score + endValue(left)
  if right ~= left then score = score + endValue(right) end
  -- Cierre a la vista: extremos iguales y palo casi agotado. Solo
  -- interesa si vamos ligeros de puntos (estimación: mano propia
  -- baja y compañero con pocas fichas).
  if left == right then
    local played = 0
    for _, t in ipairs(board) do
      if t.a == left or t.b == left then played = played + 1 end
    end
    if played >= 6 then
      local ownPoints = M.handPoints(rest)
      local partnerCount = ctx.counts and ctx.counts[partner] or 7
      if ownPoints <= 12 and partnerCount <= 3 then
        score = score + 9
      elseif ownPoints >= 25 then
        score = score - 9
      end
    end
  end
  -- No regalar el dominó al siguiente: si le queda una ficha y los
  -- extremos le pueden encajar, penaliza (aproximación pública).
  if ctx.counts and ctx.counts[nextRival] == 1 then
    local p = math.max(probHasSuit(ctx, nextRival, left, unseen),
      probHasSuit(ctx, nextRival, right, unseen))
    score = score - p * 14
  end
  return score
end
M.heuristic = heuristic

local function pickBest(ctx, moves, rng, noise)
  local unseen = unseenTiles(ctx)
  local best, bestScore = nil, -math.huge
  for _, move in ipairs(moves) do
    local s = heuristic(ctx, move, unseen)
    if noise and noise > 0 then s = s + (rng() * 2 - 1) * noise end
    if s > bestScore then best, bestScore = move, s end
  end
  return best
end

-- Reparto hipotético de las fichas sin ver entre los otros tres
-- asientos, respetando los fallos conocidos por los pases. Es la
-- base de la IA difícil: imagina manos posibles, no mira las reales.
local function sampleHands(ctx, rng)
  local unseen = unseenTiles(ctx)
  local seats = {}
  for seat = 1, 4 do
    if seat ~= ctx.seat then seats[#seats + 1] = seat end
  end
  local need = {}
  for _, seat in ipairs(seats) do
    need[seat] = ctx.counts and ctx.counts[seat] or 0
  end
  local totalNeed = need[seats[1]] + need[seats[2]] + need[seats[3]]
  if totalNeed ~= #unseen then return nil end
  for attempt = 1, 60 do
    local tiles = {}
    for i, t in ipairs(unseen) do tiles[i] = t end
    M.shuffle(tiles, rng)
    -- Primero las fichas más restringidas por los fallos.
    table.sort(tiles, function(x, y)
      local function options(t)
        local n = 0
        for _, seat in ipairs(seats) do
          local v = ctx.voids and ctx.voids[seat]
          if not (v and (v[t.a] or v[t.b])) then n = n + 1 end
        end
        return n
      end
      return options(x) < options(y)
    end)
    local hands = { [seats[1]] = {}, [seats[2]] = {}, [seats[3]] = {} }
    local left = { [seats[1]] = need[seats[1]],
      [seats[2]] = need[seats[2]], [seats[3]] = need[seats[3]] }
    local ok = true
    local function assign(i)
      if i > #tiles then return true end
      local t = tiles[i]
      local order = { seats[1], seats[2], seats[3] }
      -- Orden aleatorio de asientos candidatos.
      for k = 3, 2, -1 do
        local j = math.floor(rng() * k) + 1
        order[k], order[j] = order[j], order[k]
      end
      for _, seat in ipairs(order) do
        local v = ctx.voids and ctx.voids[seat]
        if left[seat] > 0 and not (v and (v[t.a] or v[t.b])) then
          left[seat] = left[seat] - 1
          hands[seat][#hands[seat] + 1] = t
          if assign(i + 1) then return true end
          hands[seat][#hands[seat]] = nil
          left[seat] = left[seat] + 1
        end
      end
      return false
    end
    ok = assign(1)
    if ok then return hands end
  end
  return nil
end
M.sampleHands = sampleHands

-- Simula el resto de la mano desde una posición completa (manos
-- hipotéticas) con política heurística para todos. Devuelve los
-- puntos netos para la pareja de ctx.seat (positivo si gana).
local function rollout(ctx, hands, board, turn, passStreak, rng)
  local voids = { {}, {}, {}, {} }
  for seat = 1, 4 do
    if ctx.voids and ctx.voids[seat] then
      for v = 0, 6 do voids[seat][v] = ctx.voids[seat][v] end
    end
  end
  local guard = 0
  while guard < 80 do
    guard = guard + 1
    local moves = M.legalMoves(hands[turn], board)
    if #moves == 0 then
      local left, right = M.ends(board)
      if left then voids[turn][left] = true end
      if right then voids[turn][right] = true end
      passStreak = passStreak + 1
      if passStreak >= 4 then
        local result = M.scoreHand(hands, "cierre")
        if not result.winnerTeam then return 0 end
        local sign = result.winnerTeam == M.teamOf(ctx.seat) and 1 or -1
        return sign * result.points
      end
    else
      passStreak = 0
      local counts = {}
      for seat = 1, 4 do counts[seat] = #hands[seat] end
      local subCtx = { seat = turn, hand = hands[turn], board = board,
        counts = counts, voids = voids }
      local move = pickBest(subCtx, moves, rng, 1.5)
      M.removeTile(hands[turn], move.tile)
      M.place(board, move.tile, move.side)
      if #hands[turn] == 0 then
        local result = M.scoreHand(hands, "domino", turn)
        local sign = result.winnerTeam == M.teamOf(ctx.seat) and 1 or -1
        return sign * result.points
      end
    end
    turn = M.nextSeat(turn)
  end
  return 0
end

-- Elige jugada o nil para pasar.
-- ctx: { seat, hand, board, counts, voids, forced, level, rng }
function M.chooseMove(ctx)
  local rng = ctx.rng or math.random
  local moves = M.legalMoves(ctx.hand, ctx.board, ctx.forced)
  if #moves == 0 then return nil end
  if #moves == 1 then return moves[1] end
  local level = ctx.level or "medio"
  if level == "facil" then
    -- Heurística floja con despistes: a veces juega al azar y casi
    -- siempre suelta la ficha gorda que encaja.
    if rng() < 0.30 then
      return moves[math.floor(rng() * #moves) + 1]
    end
    return pickBest(ctx, moves, rng, 9)
  elseif level == "medio" then
    return pickBest(ctx, moves, rng, 1.2)
  end
  -- Difícil: Monte Carlo con manos hipotéticas compatibles con los
  -- pases, más la heurística como prior. Sin mirar manos reales.
  local unseenCount = #unseenTiles(ctx)
  local samples = unseenCount <= 9 and 72 or 40
  local unseen = unseenTiles(ctx)
  local totals, used = {}, 0
  for i, move in ipairs(moves) do
    totals[i] = heuristic(ctx, move, unseen) * 0.35
  end
  for _ = 1, samples do
    local sampled = sampleHands(ctx, rng)
    if sampled then
      used = used + 1
      for i, move in ipairs(moves) do
        local hands = {}
        for seat = 1, 4 do
          if seat == ctx.seat then
            hands[seat] = M.handCopy(ctx.hand)
            M.removeTile(hands[seat], move.tile)
          else
            hands[seat] = M.handCopy(sampled[seat])
          end
        end
        local board = M.boardCopy(ctx.board)
        M.place(board, move.tile, move.side)
        if #hands[ctx.seat] == 0 then
          local result = M.scoreHand(hands, "domino", ctx.seat)
          totals[i] = totals[i] + result.points
        else
          totals[i] = totals[i] + rollout(ctx, hands, board,
            M.nextSeat(ctx.seat), 0, rng)
        end
      end
    end
  end
  if used == 0 then return pickBest(ctx, moves, rng, 0.5) end
  local best, bestScore = nil, -math.huge
  for i, move in ipairs(moves) do
    if totals[i] > bestScore then best, bestScore = move, totals[i] end
  end
  return best
end

return M
