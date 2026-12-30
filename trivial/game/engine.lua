-- Motor de Trivial (Smok): tablero circular de 36 casillas.
-- Seis sedes de quesito (una por categoría) cada 6 casillas,
-- casillas de categoría entre ellas y casillas de "tira otra vez".
local E = {}
E.CATS = {
  { id="geo",     name="Geografía",            short="GEO", color={0.20,0.45,0.95} },
  { id="hist",    name="Historia",             short="HIS", color={0.95,0.75,0.20} },
  { id="arte",    name="Arte y literatura",    short="ART", color={0.65,0.35,0.85} },
  { id="ciencia", name="Ciencia y naturaleza", short="CIE", color={0.25,0.75,0.40} },
  { id="deporte", name="Deportes y ocio",      short="DEP", color={0.95,0.50,0.20} },
  { id="espect",  name="Espectáculos",         short="ESP", color={0.92,0.35,0.55} },
}
E.CELLS = 36
-- Casilla i (0..35): sede si i%6==0 (categoría i/6+1);
-- "tira otra vez" si i%6==3; si no, categoría rotando.
function E.cell(i)
  i = ((i % E.CELLS) + E.CELLS) % E.CELLS
  local r = i % 6
  if r == 0 then return { kind="hq", cat=math.floor(i/6)+1 } end
  if r == 3 then return { kind="roll" } end
  return { kind="cat", cat=((i + math.floor(i/6)) % 6) + 1 }
end
function E.dest(pos, roll, dir)
  return ((pos + dir * roll) % E.CELLS + E.CELLS) % E.CELLS
end
function E.wedgeCount(p)
  local n=0; for i=1,6 do if p.wedges[i] then n=n+1 end end; return n
end
function E.needed(mode) return mode=="rapido" and 3 or 6 end
function E.complete(p, mode) return E.wedgeCount(p) >= E.needed(mode) end
-- IA elige dirección: sede que le falta > sede final > categoría
-- floja > tira otra vez > cualquiera. Devuelve dir, motivo.
function E.aiDirection(p, roll, mode)
  local best, bestScore = 1, -1e9
  for _,dir in ipairs({1,-1}) do
    local c = E.cell(E.dest(p.pos, roll, dir))
    local s = math.random() * 2
    if c.kind=="hq" then
      if E.complete(p, mode) then s=s+100
      elseif not p.wedges[c.cat] then s=s+90
      else s=s+10 end
    elseif c.kind=="roll" then s=s+35
    else
      local st=p.stats[c.cat]; local acc=(st.ok+1)/(st.asked+2)
      s=s+20+acc*15
      if not p.wedges[c.cat] then s=s+8 end
    end
    if s>bestScore then bestScore, best = s, dir end
  end
  return best
end
-- Probabilidad de acierto IA según nivel y dificultad 1..3.
function E.aiChance(level, diff)
  local base = { facil=0.45, medio=0.62, dificil=0.78 }
  local pen = { [1]=0.12, [2]=0, [3]=-0.16 }
  return math.max(0.08, math.min(0.95, (base[level] or 0.62) + (pen[diff] or 0)))
end
function E.newPlayer(kind, seat)
  local p={ kind=kind, seat=seat, pos=(seat-1)*9 % 36, wedges={}, stats={},
            streak=0, bestStreak=0, asked=0, ok=0 }
  for i=1,6 do p.wedges[i]=false; p.stats[i]={asked=0,ok=0} end
  return p
end
-- Aplica respuesta. Devuelve evento: win|wedge|correct|wrong|finalwrong
function E.answer(p, cat, correct, isHQ, mode)
  p.asked=p.asked+1; p.stats[cat].asked=p.stats[cat].asked+1
  if not correct then p.streak=0
    if isHQ and E.complete(p,mode) then return "finalwrong" end
    return "wrong" end
  p.ok=p.ok+1; p.stats[cat].ok=p.stats[cat].ok+1
  p.streak=p.streak+1; if p.streak>p.bestStreak then p.bestStreak=p.streak end
  if isHQ and E.complete(p,mode) then return "win" end
  if isHQ and not p.wedges[cat] then p.wedges[cat]=true; return "wedge" end
  return "correct"
end
return E
