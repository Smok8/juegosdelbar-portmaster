-- Motor de Mini Guay: símbolos, tiras, premios y doble o nada.
-- Créditos ficticios, sin dinero real. Arte y reglas de esta recreación.
local E = {}

E.SYMBOLS = {
  manzana = { name="Manzana", color={0.85,0.15,0.18} },
  campana = { name="Campana", color={0.95,0.75,0.15} },
  bar     = { name="BAR",     color={0.15,0.15,0.20} },
  siete   = { name="7",       color={0.80,0.10,0.35} },
  uvas    = { name="Uvas",    color={0.45,0.20,0.70} },
  naranja = { name="Naranja", color={0.95,0.50,0.10} },
  limon   = { name="Limón",   color={0.95,0.85,0.20} },
  cereza  = { name="Cerezas", color={0.85,0.10,0.25} },
  estrella= { name="Estrella",color={0.20,0.55,0.95} },
}
E.ORDER = {"manzana","campana","bar","siete","uvas","naranja","limon","cereza","estrella"}
E.FRUITS = { manzana=true, uvas=true, naranja=true, limon=true, cereza=true }

-- Multiplicadores sobre la apuesta. Con 25, tres manzanas = 5000.
E.PAY = {
  manzana=200, campana=120, bar=80, siete=60, uvas=35,
  naranja=25, limon=15, cereza=10, estrella=50,
}
E.ONE_CHERRY = 1
E.BETS = {25, 50, 100}

-- Tiras de 20 posiciones por visor (frecuencias distintas por rodillo).
E.STRIPS = {
  {"cereza","limon","naranja","cereza","uvas","limon","estrella","naranja",
   "cereza","siete","limon","uvas","naranja","bar","cereza","limon",
   "campana","naranja","manzana","uvas"},
  {"limon","cereza","naranja","uvas","cereza","limon","siete","naranja",
   "estrella","cereza","limon","bar","uvas","naranja","cereza","limon",
   "campana","uvas","manzana","naranja"},
  {"naranja","limon","cereza","uvas","naranja","estrella","limon","cereza",
   "siete","naranja","limon","uvas","bar","cereza","naranja","limon",
   "campana","cereza","manzana","uvas"},
}

function E.evaluate(a, b, c, bet)
  bet = bet or 25
  if a == b and b == c then
    return { mult=E.PAY[a], prize=E.PAY[a]*bet, kind="tres",
             label="¡Tres "..E.SYMBOLS[a].name.."!" }
  end
  if a == "cereza" then
    return { mult=E.ONE_CHERRY, prize=E.ONE_CHERRY*bet, kind="cereza1",
             label="Cereza a la izquierda" }
  end
  return { mult=0, prize=0, kind="nada", label="Sin premio" }
end

-- rng: función que devuelve [0,1). Devuelve índices y símbolos.
function E.spin(rng)
  rng = rng or math.random
  local idx, syms = {}, {}
  for r = 1, 3 do
    idx[r] = math.floor(rng() * #E.STRIPS[r]) + 1
    syms[r] = E.STRIPS[r][idx[r]]
  end
  return idx, syms
end

-- Doble o nada: elección "rojo"/"negro", carta 1..52 (rojas 1..26).
function E.doubleOrNothing(choice, card)
  local red = card <= 26
  local win = (choice == "rojo") == red
  return win, red and "rojo" or "negro"
end

-- Retorno teórico exacto recorriendo las 8000 combinaciones.
function E.rtp()
  local total, combos, hits = 0, 0, 0
  for _, a in ipairs(E.STRIPS[1]) do
    for _, b in ipairs(E.STRIPS[2]) do
      for _, c in ipairs(E.STRIPS[3]) do
        local r = E.evaluate(a, b, c, 1)
        total = total + r.mult
        combos = combos + 1
        if r.mult > 0 then hits = hits + 1 end
      end
    end
  end
  return total / combos, hits / combos
end

return E
