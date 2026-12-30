-- Cuatro en raya: motor e IA propios (Smok). Tablero 7x6, fichas "r"/"y".
-- IA minimax con poda alfa-beta y evaluación por ventanas de 4.
local M = {}
M.COLS, M.ROWS = 7, 6
local Game = {}
Game.__index = Game
M.Game = Game

local function other(c) return c == "r" and "y" or "r" end
M.other = other

function Game.new(starter)
  local g = setmetatable({}, Game)
  g.cells = {}
  for c = 1, M.COLS do
    g.cells[c] = {}
    for r = 1, M.ROWS do g.cells[c][r] = nil end
  end
  g.heights = { 0, 0, 0, 0, 0, 0, 0 }
  g.starter = starter or "r"
  g.turnColor = g.starter
  g.history = {} -- {col=, row=, color=}
  g.winner, g.winLine = nil, nil
  return g
end

function Game:turn() return self.turnColor end
function Game:full(col) return self.heights[col] >= M.ROWS end
function Game:legalCols()
  local out = {}
  for c = 1, M.COLS do if not self:full(c) then out[#out + 1] = c end end
  return out
end
function Game:status()
  if self.winner then return { over = true, winner = self.winner, line = self.winLine } end
  if #self.history >= M.COLS * M.ROWS then return { over = true, draw = true } end
  return { over = false }
end

local DIRS = { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 1, -1 } }
-- Línea ganadora que pasa por (col,row) o nil.
function Game:lineThrough(col, row)
  local color = self.cells[col][row]
  if not color then return nil end
  for _, d in ipairs(DIRS) do
    local line = { { col, row } }
    for _, s in ipairs({ 1, -1 }) do
      local c, r = col + d[1] * s, row + d[2] * s
      while c >= 1 and c <= M.COLS and r >= 1 and r <= M.ROWS
          and self.cells[c][r] == color do
        line[#line + 1] = { c, r }
        c, r = c + d[1] * s, r + d[2] * s
      end
    end
    if #line >= 4 then
      table.sort(line, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
      return line
    end
  end
  return nil
end

-- Suelta ficha del turno en col. Devuelve {col,row,color} o nil si ilegal.
function Game:drop(col)
  if self.winner or col < 1 or col > M.COLS or self:full(col) then return nil end
  local row = self.heights[col] + 1
  self.heights[col] = row
  self.cells[col][row] = self.turnColor
  local mv = { col = col, row = row, color = self.turnColor }
  self.history[#self.history + 1] = mv
  local line = self:lineThrough(col, row)
  if line then self.winner, self.winLine = self.turnColor, line end
  self.turnColor = other(self.turnColor)
  return mv
end

function Game:undo()
  local mv = table.remove(self.history)
  if not mv then return nil end
  self.cells[mv.col][mv.row] = nil
  self.heights[mv.col] = self.heights[mv.col] - 1
  self.winner, self.winLine = nil, nil
  self.turnColor = mv.color
  return mv
end

function Game:clone()
  local g = Game.new(self.starter)
  for _, mv in ipairs(self.history) do g:drop(mv.col) end
  return g
end

-- Serializa como columnas jugadas: "4435..." (para guardar/LAN).
function Game:serialize()
  local t = {}
  for _, mv in ipairs(self.history) do t[#t + 1] = tostring(mv.col) end
  return table.concat(t)
end
function M.fromMoves(starter, str)
  local g = Game.new(starter)
  for ch in (str or ""):gmatch("%d") do
    if not g:drop(tonumber(ch)) then return nil end
  end
  return g
end

-- IA -----------------------------------------------------------------------
local ORDER = { 4, 3, 5, 2, 6, 1, 7 } -- centro primero: mejor poda
local WINDOW_SCORE = { [0] = 0, 2, 12, 90 }
local function evalBoard(g, me)
  local foe = other(me)
  local score = 0
  for c = 1, M.COLS do
    for r = 1, M.ROWS do
      if g.cells[c][r] == me then score = score + (4 - math.abs(4 - c)) end
    end
  end
  for _, d in ipairs(DIRS) do
    for c = 1, M.COLS do
      for r = 1, M.ROWS do
        local cEnd, rEnd = c + d[1] * 3, r + d[2] * 3
        if cEnd >= 1 and cEnd <= M.COLS and rEnd >= 1 and rEnd <= M.ROWS then
          local mine, theirs = 0, 0
          for k = 0, 3 do
            local v = g.cells[c + d[1] * k][r + d[2] * k]
            if v == me then mine = mine + 1
            elseif v == foe then theirs = theirs + 1 end
          end
          if theirs == 0 then score = score + WINDOW_SCORE[mine]
          elseif mine == 0 then score = score - WINDOW_SCORE[theirs] * 1.1 end
        end
      end
    end
  end
  return score
end

local function minimax(g, depth, alpha, beta, me)
  if g.winner then
    return (g.winner == me and 1 or -1) * (100000 + depth * 100)
  end
  if #g.history >= M.COLS * M.ROWS then return 0 end
  if depth == 0 then return evalBoard(g, me) end
  if g.turnColor == me then
    local best = -math.huge
    for _, c in ipairs(ORDER) do
      if not g:full(c) then
        g:drop(c)
        local s = minimax(g, depth - 1, alpha, beta, me)
        g:undo()
        if s > best then best = s end
        if best > alpha then alpha = best end
        if alpha >= beta then break end
      end
    end
    return best
  else
    local best = math.huge
    for _, c in ipairs(ORDER) do
      if not g:full(c) then
        g:drop(c)
        local s = minimax(g, depth - 1, alpha, beta, me)
        g:undo()
        if s < best then best = s end
        if best < beta then beta = best end
        if alpha >= beta then break end
      end
    end
    return best
  end
end

M.LEVELS = {
  facil   = { depth = 2, blunder = 0.45, label = "Fácil" },
  medio   = { depth = 4, blunder = 0.12, label = "Medio" },
  dificil = { depth = 6, blunder = 0,    label = "Difícil" },
  experto = { depth = 8, blunder = 0,    label = "Experto" },
}
M.LEVEL_ORDER = { "facil", "medio", "dificil", "experto" }

-- Mejor columna para el turno actual. rng opcional (tests).
function M.bestMove(g, levelId, rng)
  local cfg = M.LEVELS[levelId] or M.LEVELS.medio
  local legal = g:legalCols()
  if #legal == 0 then return nil end
  rng = rng or math.random
  -- Ganar ya / bloquear ya: siempre, salvo despiste en niveles bajos.
  local me = g.turnColor
  for _, c in ipairs(ORDER) do
    if not g:full(c) then
      g:drop(c); local wins = g.winner == me; g:undo()
      if wins then return c end
    end
  end
  if rng() < cfg.blunder then
    return legal[math.floor(rng() * #legal) + 1]
  end
  local best, bestCols = -math.huge, {}
  for _, c in ipairs(ORDER) do
    if not g:full(c) then
      g:drop(c)
      local s = minimax(g, cfg.depth - 1, -math.huge, math.huge, me)
      g:undo()
      if s > best + 0.001 then best, bestCols = s, { c }
      elseif s > best - 0.001 then bestCols[#bestCols + 1] = c end
    end
  end
  return bestCols[math.floor(rng() * #bestCols) + 1]
end

return M
