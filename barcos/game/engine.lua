-- Motor de Hundir los barcos: flota clásica 5-4-3-3-2 en 10x10,
-- barcos sin tocarse ni en diagonal (forma europea/de papel).
-- Sin dependencias de LÖVE: se prueba con lua a secas.
local M = {}
M.SIZE = 10
M.SHIPS = {
  { id = "portaaviones", name = "Portaaviones", len = 5 },
  { id = "acorazado", name = "Acorazado", len = 4 },
  { id = "crucero", name = "Crucero", len = 3 },
  { id = "submarino", name = "Submarino", len = 3 },
  { id = "patrullero", name = "Patrullero", len = 2 },
}
M.LEVELS = {
  facil = { label = "Fácil" }, medio = { label = "Medio" },
  dificil = { label = "Difícil" },
}
M.LEVEL_ORDER = { "facil", "medio", "dificil" }

function M.key(x, y) return x .. "," .. y end
function M.inside(x, y)
  return x >= 1 and x <= M.SIZE and y >= 1 and y <= M.SIZE
end
function M.coord(x, y) return string.char(64 + x) .. y end

function M.cellsFor(x, y, len, horiz)
  local cells = {}
  for i = 0, len - 1 do
    cells[#cells + 1] = { x = horiz and x + i or x,
      y = horiz and y or y + i }
  end
  return cells
end

-- ships: lista de {id,name,len,x,y,horiz,hits}
function M.canPlace(ships, x, y, len, horiz, ignoreIdx)
  local cells = M.cellsFor(x, y, len, horiz)
  for _, c in ipairs(cells) do
    if not M.inside(c.x, c.y) then return false end
  end
  for idx, s in ipairs(ships) do
    if idx ~= ignoreIdx then
      for _, sc in ipairs(M.cellsFor(s.x, s.y, s.len, s.horiz)) do
        for _, c in ipairs(cells) do
          if math.abs(sc.x - c.x) <= 1 and math.abs(sc.y - c.y) <= 1 then
            return false
          end
        end
      end
    end
  end
  return true
end

function M.place(ships, shipIdx, x, y, horiz)
  local def = M.SHIPS[shipIdx]
  if not def or ships[shipIdx] then return false end
  if not M.canPlace(ships, x, y, def.len, horiz) then return false end
  ships[shipIdx] = { id = def.id, name = def.name, len = def.len,
    x = x, y = y, horiz = horiz, hits = 0 }
  return true
end

function M.fleetComplete(ships)
  for i = 1, #M.SHIPS do if not ships[i] then return false end end
  return true
end

function M.randomFleet(rng, existing)
  rng = rng or math.random
  local ships = existing or {}
  for i, def in ipairs(M.SHIPS) do
    if not ships[i] then
      local done = false
      for _ = 1, 500 do
        local horiz = rng(2) == 1
        local x = rng(M.SIZE - (horiz and def.len - 1 or 0))
        local y = rng(M.SIZE - (horiz and 0 or def.len - 1))
        if M.place(ships, i, x, y, horiz) then done = true; break end
      end
      if not done then return M.randomFleet(rng) end
    end
  end
  return ships
end

-- Codificación compacta: por barco x,y,h|v separados por ;
function M.encodeFleet(ships)
  local parts = {}
  for i = 1, #M.SHIPS do
    local s = ships[i]
    if not s then return nil end
    parts[#parts + 1] = string.format("%d,%d,%s", s.x, s.y,
      s.horiz and "h" or "v")
  end
  return table.concat(parts, ";")
end

function M.decodeFleet(str)
  if type(str) ~= "string" then return nil end
  local ships, idx = {}, 0
  for part in (str .. ";"):gmatch("([^;]*);") do
    idx = idx + 1
    if idx > #M.SHIPS then return nil end
    local x, y, o = part:match("^(%d+),(%d+),([hv])$")
    if not x then return nil end
    if not M.place(ships, idx, tonumber(x), tonumber(y), o == "h") then
      return nil
    end
  end
  if idx ~= #M.SHIPS or not M.fleetComplete(ships) then return nil end
  return ships
end

function M.shipAt(ships, x, y)
  for i, s in ipairs(ships) do
    if s then
      for _, c in ipairs(M.cellsFor(s.x, s.y, s.len, s.horiz)) do
        if c.x == x and c.y == y then return i, s end
      end
    end
  end
  return nil
end

-- shots: mapa key->"miss"|"hit"|"sunk" del atacante sobre esta flota.
-- Devuelve result, shipIdx, sunkCells, winner  o nil si inválido.
function M.shoot(ships, shots, x, y)
  if not M.inside(x, y) or shots[M.key(x, y)] then return nil end
  local idx, s = M.shipAt(ships, x, y)
  if not idx then
    shots[M.key(x, y)] = "miss"
    return "miss", nil, nil, false
  end
  s.hits = s.hits + 1
  if s.hits >= s.len then
    local cells = M.cellsFor(s.x, s.y, s.len, s.horiz)
    for _, c in ipairs(cells) do shots[M.key(c.x, c.y)] = "sunk" end
    local winner = true
    for _, o in ipairs(ships) do
      if o.hits < o.len then winner = false end
    end
    return "sunk", idx, cells, winner
  end
  shots[M.key(x, y)] = "hit"
  return "hit", idx, nil, false
end

function M.remainingLengths(ships)
  local out = {}
  for _, s in ipairs(ships) do
    if s.hits < s.len then out[#out + 1] = s.len end
  end
  return out
end

-- IA -----------------------------------------------------------------------
-- Conocimiento del atacante: shots + longitudes que quedan a flote.
local function unknownCells(shots)
  local out = {}
  for y = 1, M.SIZE do for x = 1, M.SIZE do
    if not shots[M.key(x, y)] then out[#out + 1] = { x = x, y = y } end
  end end
  return out
end
local function unsunkHits(shots)
  local out = {}
  for k, v in pairs(shots) do
    if v == "hit" then
      local x, y = k:match("^(%d+),(%d+)$")
      out[#out + 1] = { x = tonumber(x), y = tonumber(y) }
    end
  end
  return out
end
local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local function targetCandidates(shots)
  local hits = unsunkHits(shots)
  if #hits == 0 then return {} end
  local cand, seen = {}, {}
  local function add(x, y, w)
    if M.inside(x, y) and not shots[M.key(x, y)] then
      local k = M.key(x, y)
      if seen[k] then seen[k].w = seen[k].w + w
      else
        local c = { x = x, y = y, w = w }
        seen[k] = c; cand[#cand + 1] = c
      end
    end
  end
  -- Línea de tocados: prolongar extremos pesa mucho.
  local byKey = {}
  for _, h in ipairs(hits) do byKey[M.key(h.x, h.y)] = true end
  for _, h in ipairs(hits) do
    for _, d in ipairs(DIRS) do
      if byKey[M.key(h.x + d[1], h.y + d[2])] then
        -- extremo en sentido contrario y prolongación
        add(h.x - d[1], h.y - d[2], 10)
        local nx, ny = h.x + d[1], h.y + d[2]
        while byKey[M.key(nx, ny)] do nx, ny = nx + d[1], ny + d[2] end
        add(nx, ny, 10)
      end
    end
    for _, d in ipairs(DIRS) do add(h.x + d[1], h.y + d[2], 3) end
  end
  return cand
end

local function pickBest(cands, rng)
  local best = -1
  for _, c in ipairs(cands) do if c.w > best then best = c.w end end
  local top = {}
  for _, c in ipairs(cands) do
    if c.w == best then top[#top + 1] = c end
  end
  return top[rng(#top)]
end

-- Densidad de probabilidad: superponer todas las colocaciones
-- compatibles de los barcos que quedan; con tocados sin hundir,
-- solo cuentan colocaciones que los cubran (peso por cobertura).
function M.densityScores(shots, remaining)
  local scores = {}
  local hits = unsunkHits(shots)
  local hitSet = {}
  for _, h in ipairs(hits) do hitSet[M.key(h.x, h.y)] = true end
  for _, len in ipairs(remaining) do
    for horizI = 1, 2 do
      local horiz = horizI == 1
      for y = 1, M.SIZE do for x = 1, M.SIZE do
        local cells = M.cellsFor(x, y, len, horiz)
        local ok, covers = true, 0
        for _, c in ipairs(cells) do
          if not M.inside(c.x, c.y) then ok = false; break end
          local v = shots[M.key(c.x, c.y)]
          if v == "miss" or v == "sunk" then ok = false; break end
          if v == "hit" then covers = covers + 1 end
          -- Sin tocarse: junto a un hundido no puede haber otro barco.
          for dy = -1, 1 do for dx = -1, 1 do
            if shots[M.key(c.x + dx, c.y + dy)] == "sunk"
              and not (dx == 0 and dy == 0) then
              -- salvo que la casilla vecina sea del propio barco
              local own = false
              for _, o in ipairs(cells) do
                if o.x == c.x + dx and o.y == c.y + dy then own = true end
              end
              if not own then ok = false end
            end
          end end
          if not ok then break end
        end
        if ok and (#hits == 0 or covers > 0) then
          local w = 1 + covers * covers * 4
          for _, c in ipairs(cells) do
            if not shots[M.key(c.x, c.y)] then
              local k = M.key(c.x, c.y)
              scores[k] = (scores[k] or 0) + w
            end
          end
        end
      end end
    end
  end
  return scores
end

function M.chooseShot(level, shots, remaining, rng)
  rng = rng or math.random
  local unknown = unknownCells(shots)
  if #unknown == 0 then return nil end
  if level == "facil" then
    -- Caza al azar; a veces persigue un tocado y a veces se despista.
    local cand = targetCandidates(shots)
    if #cand > 0 and rng() < 0.55 then
      local c = cand[rng(#cand)]
      return c.x, c.y
    end
    local c = unknown[rng(#unknown)]
    return c.x, c.y
  elseif level == "medio" then
    local cand = targetCandidates(shots)
    if #cand > 0 then
      local c = pickBest(cand, rng)
      return c.x, c.y
    end
    -- Caza en damero según el barco más pequeño que queda.
    local minLen = math.min(unpack(remaining))
    local parity = {}
    for _, c in ipairs(unknown) do
      if (c.x + c.y) % minLen == 0 then parity[#parity + 1] = c end
    end
    if #parity == 0 then parity = unknown end
    local c = parity[rng(#parity)]
    return c.x, c.y
  else
    local scores = M.densityScores(shots, remaining)
    local cand = {}
    for _, c in ipairs(unknown) do
      cand[#cand + 1] = { x = c.x, y = c.y, w = scores[M.key(c.x, c.y)] or 0 }
    end
    local c = pickBest(cand, rng)
    return c.x, c.y
  end
end

-- Codificación de disparos para guardar: 100 caracteres . m h s
function M.encodeShots(shots)
  local chars = {}
  for y = 1, M.SIZE do for x = 1, M.SIZE do
    local v = shots[M.key(x, y)]
    chars[#chars + 1] = v == "miss" and "m" or v == "hit" and "h"
      or v == "sunk" and "s" or "."
  end end
  return table.concat(chars)
end
function M.decodeShots(str)
  if type(str) ~= "string" or #str ~= 100 then return nil end
  local shots, i = {}, 0
  for y = 1, M.SIZE do for x = 1, M.SIZE do
    i = i + 1
    local c = str:sub(i, i)
    if c == "m" then shots[M.key(x, y)] = "miss"
    elseif c == "h" then shots[M.key(x, y)] = "hit"
    elseif c == "s" then shots[M.key(x, y)] = "sunk"
    elseif c ~= "." then return nil end
  end end
  return shots
end
-- Reconstruye hits de una flota desde los disparos recibidos.
function M.applyShotsToFleet(ships, shots)
  for _, s in ipairs(ships) do s.hits = 0 end
  for k, v in pairs(shots) do
    if v == "hit" or v == "sunk" then
      local x, y = k:match("^(%d+),(%d+)$")
      local _, s = M.shipAt(ships, tonumber(x), tonumber(y))
      if s then s.hits = s.hits + 1 end
    end
  end
end

return M
