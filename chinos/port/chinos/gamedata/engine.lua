-- Los chinos: motor puro (sin LÖVE).
-- Cada jugador esconde 0..3 monedas en el puño (en el modo retirar,
-- como mucho las que le quedan), todos cantan por turnos el total
-- que creen que hay entre todas las manos, sin repetir número, y
-- gana la mano quien acierta el total exacto. Si nadie acierta,
-- la mano no suma. Partidas a 2 o 5 manos ganadas, o a retirar
-- moneda: quien gana una mano retira una de las suyas y gana la
-- partida quien se queda sin monedas.
local M = {}

M.LEVELS = {
  facil = { label = "Fácil" }, medio = { label = "Medio" },
  dificil = { label = "Difícil" },
}
M.LEVEL_ORDER = { "facil", "medio", "dificil" }
M.MODES = {
  manos2 = { label = "A 2 manos", target = 2 },
  manos5 = { label = "A 5 manos", target = 5 },
  retirar = { label = "Retirar moneda", target = 0 },
}
M.MODE_ORDER = { "manos2", "manos5", "retirar" }

function M.maxHide(mode, coins)
  if mode == "retirar" then return math.max(0, math.min(3, coins or 3)) end
  return 3
end

-- Orden de cantada: empieza starter y sigue por asientos activos.
function M.callOrder(active, starter)
  local idx = 1
  for i, s in ipairs(active) do if s == starter then idx = i end end
  local out = {}
  for i = 0, #active - 1 do
    out[#out + 1] = active[(idx - 1 + i) % #active + 1]
  end
  return out
end

function M.totalOf(hidden, active)
  local t = 0
  for _, s in ipairs(active) do t = t + (hidden[s] or 0) end
  return t
end

-- Ganador de la mano: quien cantó el total. nil si nadie.
function M.handWinner(hidden, calls, active)
  local total = M.totalOf(hidden, active)
  for _, s in ipairs(active) do
    if calls[s] == total then return s, total end
  end
  return nil, total
end

function M.validCall(call, taken, maxTotal)
  return type(call) == "number" and call == math.floor(call)
    and call >= 0 and call <= maxTotal and not taken[call]
end

-- Memoria de la IA sobre cada rival: cuántas veces escondió cada
-- cantidad y cómo cantó respecto a lo que él mismo escondía
-- (farol alto si canta muy por encima de su puño).
function M.newMemory()
  return { hide = {}, callBias = {}, seen = 0 }
end

function M.observe(mem, seat, hidden, call)
  if not mem or hidden == nil then return end
  mem.hide[seat] = mem.hide[seat] or { 0, 0, 0, 0 }
  mem.hide[seat][hidden + 1] = mem.hide[seat][hidden + 1] + 1
  if call ~= nil then
    mem.callBias[seat] = mem.callBias[seat] or { sum = 0, n = 0 }
    local b = mem.callBias[seat]
    b.sum = b.sum + (call - hidden); b.n = b.n + 1
  end
  mem.seen = mem.seen + 1
end

local PRIOR = { 0.16, 0.34, 0.34, 0.16 }
-- Distribución estimada de lo que esconde un rival (0..max).
local function hideDist(mem, seat, max, level)
  local w = {}
  local counts = mem and mem.hide[seat]
  local strength = level == "dificil" and 2.2 or level == "medio" and 1.1 or 0
  for v = 0, max do
    w[v] = PRIOR[v + 1] * 6 + strength * (counts and counts[v + 1] or 0)
    if level == "facil" then w[v] = 1 end
  end
  local sum = 0
  for v = 0, max do sum = sum + w[v] end
  for v = 0, max do w[v] = w[v] / sum end
  return w
end
M.hideDist = hideDist

-- Distribución del total de los demás (convolución).
function M.othersDist(mem, mySeat, active, maxes, level)
  local dist = { [0] = 1 }
  local maxSum = 0
  for _, s in ipairs(active) do
    if s ~= mySeat then
      local d = hideDist(mem, s, maxes[s], level)
      local nd = {}
      for t, p in pairs(dist) do
        for v = 0, maxes[s] do
          nd[t + v] = (nd[t + v] or 0) + p * d[v]
        end
      end
      dist = nd
      maxSum = maxSum + maxes[s]
    end
  end
  return dist, maxSum
end

local function pickWeighted(weights, rng)
  local sum = 0
  for _, w in pairs(weights) do sum = sum + w end
  local r = (rng and rng() or math.random()) * sum
  local keys = {}
  for k in pairs(weights) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do
    r = r - weights[k]
    if r <= 0 then return k end
  end
  return keys[#keys]
end

-- Elegir cuántas esconder. ctx: seat, active, maxes, level, memory,
-- position (puesto en la cantada, 1 = abre), rng.
function M.chooseHidden(ctx)
  local max = ctx.maxes[ctx.seat]
  local rng = ctx.rng
  if ctx.level == "facil" then
    if (rng and rng() or math.random()) < 0.45 then
      return math.floor((rng and rng() or math.random()) * (max + 1))
    end
    local w = {}
    for v = 0, max do w[v] = PRIOR[v + 1] end
    return pickWeighted(w, rng)
  end
  -- Medio/difícil: valor de esconder v = probabilidad de que el
  -- total caiga en un número que podamos cantar con ventaja,
  -- más un punto de farol: si los rivales suelen cantar alto
  -- respecto a su puño, esconder poco les deja el total corto.
  local dist = M.othersDist(ctx.memory, ctx.seat, ctx.active,
    ctx.maxes, ctx.level)
  local bias = 0
  if ctx.memory then
    local n, sum = 0, 0
    for _, s in ipairs(ctx.active) do
      local b = ctx.memory.callBias[s]
      if s ~= ctx.seat and b and b.n > 0 then
        sum = sum + b.sum / b.n; n = n + 1
      end
    end
    if n > 0 then bias = sum / n end
  end
  local w = {}
  for v = 0, max do
    local best = 0
    for t, p in pairs(dist) do
      if p > best then best = p end
    end
    -- El total más probable se desplaza con v; premia que ese
    -- total sea "cantable" sin pisar lo que otros ya cantaron
    -- (al esconder aún no hay cantadas, pero abrir da ventaja).
    local center = 0
    for t, p in pairs(dist) do center = center + t * p end
    local total = center + v
    local edge = 1 - math.abs(total - (center + max / 2)) * 0.06
    local bluff = 1
    if ctx.level == "dificil" then
      if bias > 1.6 then bluff = 1 + (max - v) * 0.16
      elseif bias < 0.4 then bluff = 1 + v * 0.16 end
      -- Quien abre puede permitirse extremos: canta primero.
      if ctx.position == 1 and (v == 0 or v == max) then
        bluff = bluff * 1.25
      end
    end
    w[v] = math.max(0.02, best * edge * bluff)
    -- Aplanar para no ser predecible.
    w[v] = w[v] ^ (ctx.level == "dificil" and 1.6 or 1.1)
  end
  return pickWeighted(w, rng)
end

-- Elegir cantada. ctx: seat, hidden (lo mío), active, maxes,
-- taken (conjunto de números ya cantados), calls (por asiento),
-- level, memory, remaining (cuántos cantan después), rng.
function M.chooseCall(ctx)
  local dist, maxOthers = M.othersDist(ctx.memory, ctx.seat,
    ctx.active, ctx.maxes, ctx.level)
  local maxTotal = ctx.hidden + maxOthers
  local probs = {}
  for call = 0, maxTotal do
    if not ctx.taken[call] then
      probs[call] = dist[call - ctx.hidden] or 0
    end
  end
  if ctx.level == "facil" then
    local w = {}
    for call, p in pairs(probs) do w[call] = 0.25 + p end
    return pickWeighted(w, ctx.rng)
  end
  -- Medio: casi siempre el total más probable libre.
  -- Difícil: además lee las cantadas previas — quien cantó muy
  -- alto probablemente esconde mucho, y quien cantó bajo, poco;
  -- eso desplaza la distribución de los que ya cantaron.
  if ctx.level == "dificil" and ctx.calls then
    local shift = 0
    for s, call in pairs(ctx.calls) do
      if s ~= ctx.seat then
        local expected = 0
        local d = hideDist(ctx.memory, s, ctx.maxes[s], "dificil")
        for v = 0, ctx.maxes[s] do expected = expected + v * d[v] end
        local bias = 1.2
        local b = ctx.memory and ctx.memory.callBias[s]
        if b and b.n >= 2 then bias = b.sum / b.n end
        -- Su cantada sugiere que esconde call - bias - (resto
        -- esperado); corregimos solo una parte, con prudencia.
        local othersExpected = 0
        for _, o in ipairs(ctx.active) do
          if o ~= s then othersExpected = othersExpected + 1.5 end
        end
        local implied = call - bias - othersExpected
        shift = shift + (implied - expected) * 0.35
      end
    end
    if shift ~= 0 then
      local adjusted = {}
      for call, p in pairs(probs) do
        local near = (probs[call - 1] or 0) + (probs[call + 1] or 0)
        adjusted[call] = math.max(0.001, p + shift * 0.12 * (near - p))
      end
      probs = adjusted
    end
  end
  local w = {}
  local power = ctx.level == "dificil" and 3.2 or 2.0
  for call, p in pairs(probs) do w[call] = math.max(0.001, p) ^ power end
  return pickWeighted(w, ctx.rng)
end

return M
