-- Cubilete: motor puro (sin LÖVE).
-- Caras de dados de póker, de menor a mayor valor interno:
--   1 = negra (9), 2 = roja (10), 3 = J, 4 = Q, 5 = K, 6 = As.
-- Jugadas, de menor a mayor: nada, pareja, doble pareja, trío,
-- escalera, full, póker y repóker. Desempates como en el póker:
-- primero el grupo que forma la jugada y luego los dados sueltos
-- de mayor a menor.
local M = {}

M.FACES = {
  { value = 1, short = "9",  name = "negra", label = "9 negra" },
  { value = 2, short = "10", name = "roja",  label = "10 roja" },
  { value = 3, short = "J",  name = "jota",  label = "J" },
  { value = 4, short = "Q",  name = "reina", label = "Q" },
  { value = 5, short = "K",  name = "rey",   label = "K" },
  { value = 6, short = "A",  name = "as",    label = "As" },
}
M.CATEGORIES = {
  [0] = "Nada", [1] = "Pareja", [2] = "Doble pareja", [3] = "Trío",
  [4] = "Escalera", [5] = "Full", [6] = "Póker", [7] = "Repóker",
}
M.LEVELS = {
  facil   = { label = "Fácil" },
  medio   = { label = "Medio" },
  dificil = { label = "Difícil" },
}
M.LEVEL_ORDER = { "facil", "medio", "dificil" }

local function sortedDesc(dice)
  local out = {}
  for i, v in ipairs(dice) do out[i] = v end
  table.sort(out, function(a, b) return a > b end)
  return out
end
M.sortedDesc = sortedDesc

local function faceName(v, plural)
  local names = { "negras", "rojas", "jotas", "reinas", "reyes", "ases" }
  local sing = { "negra", "roja", "jota", "reina", "rey", "as" }
  return plural and names[v] or sing[v]
end

-- Evalúa cinco dados. Devuelve tabla con category (0..7), name,
-- detail (texto cantado, p. ej. "Full de reyes y ases"), score
-- numérico comparable (mayor gana) y tiebreak.
function M.evaluate(dice)
  assert(type(dice) == "table" and #dice == 5, "hacen falta 5 dados")
  local counts = {}
  for v = 1, 6 do counts[v] = 0 end
  for _, v in ipairs(dice) do
    assert(v >= 1 and v <= 6, "dado fuera de rango")
    counts[v] = counts[v] + 1
  end
  -- Grupos ordenados por tamaño y luego por valor, ambos descendentes.
  local groups = {}
  for v = 6, 1, -1 do
    if counts[v] > 0 then groups[#groups + 1] = { value = v, count = counts[v] } end
  end
  table.sort(groups, function(a, b)
    if a.count ~= b.count then return a.count > b.count end
    return a.value > b.value
  end)
  local desc = sortedDesc(dice)
  local isStraight = #groups == 5 and desc[1] - desc[5] == 4
  local cat, tie, detail
  if groups[1].count == 5 then
    cat = 7
    tie = { groups[1].value }
    detail = "Repóker de " .. faceName(groups[1].value, true)
  elseif groups[1].count == 4 then
    cat = 6
    tie = { groups[1].value, groups[2].value }
    detail = "Póker de " .. faceName(groups[1].value, true)
  elseif groups[1].count == 3 and groups[2].count == 2 then
    cat = 5
    tie = { groups[1].value, groups[2].value }
    detail = "Full de " .. faceName(groups[1].value, true)
      .. " y " .. faceName(groups[2].value, true)
  elseif isStraight then
    cat = 4
    tie = { desc[1] }
    detail = desc[1] == 6 and "Escalera mayor (10 a As)"
      or "Escalera menor (9 a K)"
  elseif groups[1].count == 3 then
    cat = 3
    tie = { groups[1].value }
    for _, g in ipairs(groups) do
      if g.count == 1 then tie[#tie + 1] = g.value end
    end
    detail = "Trío de " .. faceName(groups[1].value, true)
  elseif groups[1].count == 2 and groups[2].count == 2 then
    cat = 2
    tie = { groups[1].value, groups[2].value, groups[3].value }
    detail = "Doble pareja de " .. faceName(groups[1].value, true)
      .. " y " .. faceName(groups[2].value, true)
  elseif groups[1].count == 2 then
    cat = 1
    tie = { groups[1].value }
    for _, g in ipairs(groups) do
      if g.count == 1 then tie[#tie + 1] = g.value end
    end
    detail = "Pareja de " .. faceName(groups[1].value, true)
  else
    cat = 0
    tie = desc
    detail = "Nada, " .. faceName(desc[1]) .. " alto"
  end
  -- Puntuación comparable: categoría y desempate en base 7.
  local score = cat
  for i = 1, 5 do score = score * 7 + (tie[i] or 0) end
  return {
    category = cat, name = M.CATEGORIES[cat], detail = detail,
    tiebreak = tie, score = score, dice = desc,
  }
end

function M.compare(a, b)
  local ea, eb = M.evaluate(a), M.evaluate(b)
  if ea.score > eb.score then return 1 end
  if ea.score < eb.score then return -1 end
  return 0
end

-- Utilidad 0..1 de una jugada cuando aún no hay mano rival que batir:
-- aproxima el percentil de la jugada entre todas las tiradas posibles.
local CAT_UTILITY = { [0] = 0.03, [1] = 0.28, [2] = 0.58, [3] = 0.74,
  [4] = 0.82, [5] = 0.89, [6] = 0.965, [7] = 0.997 }
local function utility(ev, targetScore)
  if targetScore then
    if ev.score > targetScore then return 1 end
    if ev.score == targetScore then return 0.5 end
    return 0
  end
  local base = CAT_UTILITY[ev.category]
  local nextBase = CAT_UTILITY[ev.category + 1] or 1
  -- Fracción dentro de la categoría según el desempate.
  local frac, weight = 0, 1
  for i = 1, 5 do
    weight = weight / 7
    frac = frac + ((ev.tiebreak[i] or 0) / 6) * weight * 7 / 7
  end
  frac = math.min(1, frac)
  return base + (nextBase - base) * frac
end
M.utility = utility

-- Enumeración exacta eficiente: solo hay 252 manos distintas como
-- multiconjunto. Se memorizan la evaluación de cada mano, las
-- transiciones al relanzar desde cada subconjunto apartado y el
-- valor óptimo por mano/tiradas restantes/objetivo.
local evalCache, transitionCache, valueCache = {}, {}, {}
local function countsOf(dice)
  local c = { 0, 0, 0, 0, 0, 0 }
  for _, v in ipairs(dice) do c[v] = c[v] + 1 end
  return c
end
local function countsKey(c)
  return c[1] .. c[2] .. c[3] .. c[4] .. c[5] .. c[6]
end
local function diceOfCounts(c)
  local out = {}
  for v = 1, 6 do for _ = 1, c[v] do out[#out + 1] = v end end
  return out
end
local function evalCounts(c)
  local key = countsKey(c)
  if not evalCache[key] then evalCache[key] = M.evaluate(diceOfCounts(c)) end
  return evalCache[key]
end
local FACT = { [0] = 1, 1, 2, 6, 24, 120 }
local function transition(heldCounts, heldTotal)
  local key = countsKey(heldCounts)
  if transitionCache[key] then return transitionCache[key] end
  local free = 5 - heldTotal
  local out = {}
  local add = { 0, 0, 0, 0, 0, 0 }
  local function rec(value, left)
    if value == 6 then
      add[6] = left
      local result = {}
      local denom = 1
      for v = 1, 6 do
        result[v] = heldCounts[v] + add[v]
        denom = denom * FACT[add[v]]
      end
      local prob = FACT[free] / denom / (6 ^ free)
      out[#out + 1] = { counts = result, prob = prob }
      return
    end
    for n = 0, left do
      add[value] = n
      rec(value + 1, left - n)
    end
  end
  rec(1, free)
  transitionCache[key] = out
  return out
end
local function subCounts(counts)
  -- Todos los subconjuntos apartables como multiconjunto, sin el total.
  local out, current = {}, { 0, 0, 0, 0, 0, 0 }
  local function rec(value, total)
    if value > 6 then
      if total < 5 then
        local copy = {}
        for v = 1, 6 do copy[v] = current[v] end
        out[#out + 1] = { counts = copy, total = total }
      end
      return
    end
    for n = 0, counts[value] do
      current[value] = n
      rec(value + 1, total + n)
    end
  end
  rec(1, 0)
  return out
end
local function handValue(counts, rollsLeft, targetScore, depth)
  local stand = utility(evalCounts(counts), targetScore)
  if rollsLeft <= 0 then return stand end
  local key = countsKey(counts) .. "/" .. rollsLeft .. "/"
    .. tostring(targetScore or 0) .. "/" .. depth
  if valueCache[key] then return valueCache[key] end
  local best = stand
  for _, sub in ipairs(subCounts(counts)) do
    local expected = 0
    for _, outcome in ipairs(transition(sub.counts, sub.total)) do
      local v
      if depth > 1 and rollsLeft > 1 then
        v = handValue(outcome.counts, rollsLeft - 1, targetScore, depth - 1)
      else
        v = utility(evalCounts(outcome.counts), targetScore)
      end
      expected = expected + outcome.prob * v
    end
    if expected > best then best = expected end
  end
  valueCache[key] = best
  return best
end

-- Elige qué dados apartar. Devuelve held[1..5] booleanos y stand=true
-- si conviene plantarse ya. targetScore: mejor jugada rival ya cerrada
-- en la ronda (o nil si aún nadie ha cerrado / va ganando de sobra).
function M.chooseHold(dice, rollsLeft, level, targetScore, rng)
  rng = rng or math.random
  local ev = M.evaluate(dice)
  if rollsLeft <= 0 then
    return { true, true, true, true, true }, true
  end
  if level == "facil" then
    -- Heurística de bar: aparta el grupo mayor (o As/K sueltos),
    -- a veces se despista o se planta antes de tiempo.
    if ev.category >= 5 and rng() < 0.8 then
      return { true, true, true, true, true }, true
    end
    if rng() < 0.18 then
      return { true, true, true, true, true }, true
    end
    local counts = countsOf(dice)
    local held = {}
    for i, v in ipairs(dice) do
      held[i] = counts[v] >= 2 or v >= 5
      if rng() < 0.12 then held[i] = not held[i] end
    end
    local all = true
    for i = 1, 5 do if not held[i] then all = false end end
    return held, all
  end
  -- Medio: mira un relanzamiento exacto. Difícil: recursivo completo.
  local depth = level == "dificil" and rollsLeft or 1
  local noise = level == "medio" and 0.015 or 0
  local bestValue = utility(ev, targetScore) + (rng() - 0.5) * noise
  local bestMask, bestStand = 31, true
  local seen = {}
  for mask = 0, 30 do
    local heldDice = {}
    for i = 1, 5 do
      if math.floor(mask / 2 ^ (i - 1)) % 2 == 1 then
        heldDice[#heldDice + 1] = dice[i]
      end
    end
    local heldCounts = countsOf(heldDice)
    local hkey = countsKey(heldCounts)
    if not seen[hkey] then
      seen[hkey] = true
      local expected = 0
      for _, outcome in ipairs(transition(heldCounts, #heldDice)) do
        local v
        if depth > 1 and rollsLeft > 1 then
          v = handValue(outcome.counts, rollsLeft - 1, targetScore, depth - 1)
        else
          v = utility(evalCounts(outcome.counts), targetScore)
        end
        expected = expected + outcome.prob * v
      end
      expected = expected + (rng() - 0.5) * noise
      if expected > bestValue + 0.0005 then
        bestValue, bestMask, bestStand = expected, mask, false
      end
    end
  end
  local held = {}
  for i = 1, 5 do
    held[i] = math.floor(bestMask / 2 ^ (i - 1)) % 2 == 1
  end
  return held, bestStand
end

-- Tirada: relanza los dados no apartados. rng() devuelve 1..6.
function M.roll(dice, held, rng)
  rng = rng or function() return math.random(1, 6) end
  local out = {}
  for i = 1, 5 do
    if dice and held and held[i] then out[i] = dice[i]
    else out[i] = rng() end
  end
  return out
end

function M.diceToString(dice)
  return table.concat(dice, "")
end
function M.diceFromString(s)
  if type(s) ~= "string" or not s:match("^[1-6][1-6][1-6][1-6][1-6]$") then
    return nil
  end
  local out = {}
  for i = 1, 5 do out[i] = tonumber(s:sub(i, i)) end
  return out
end
function M.heldToString(held)
  local chars = {}
  for i = 1, 5 do chars[i] = held and held[i] and "1" or "0" end
  return table.concat(chars)
end
function M.heldFromString(s)
  if type(s) ~= "string" or not s:match("^[01][01][01][01][01]$") then
    return nil
  end
  local out = {}
  for i = 1, 5 do out[i] = s:sub(i, i) == "1" end
  return out
end

return M
