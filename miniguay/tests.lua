local here = (arg and arg[0] or "tests.lua"):match("^(.*)/[^/]*$") or "."
local E = dofile(here .. "/game/engine.lua")
local passed, failed = 0, 0
local function check(name, cond, detail)
  if cond then passed = passed + 1; print("PASS " .. name)
  else failed = failed + 1; print("FAIL " .. name .. " -- " .. tostring(detail)) end
end
local function eq(name, got, want)
  check(name, got == want, "esperado " .. tostring(want) .. ", obtenido " .. tostring(got))
end

eq("tres manzanas 25 = 5000", E.evaluate("manzana","manzana","manzana",25).prize, 5000)
eq("tres campanas 25", E.evaluate("campana","campana","campana",25).prize, 3000)
eq("tres BAR 100", E.evaluate("bar","bar","bar",100).prize, 8000)
eq("tres cerezas 25", E.evaluate("cereza","cereza","cereza",25).prize, 250)
eq("cereza izquierda devuelve", E.evaluate("cereza","limon","uvas",50).prize, 50)
eq("cereza centro no paga", E.evaluate("limon","cereza","uvas",50).prize, 0)
eq("sin premio", E.evaluate("limon","naranja","uvas",25).prize, 0)
eq("frutas mezcladas no pagan", E.evaluate("limon","naranja","cereza",25).prize, 0)

for r = 1, 3 do eq("tira "..r.." de 20", #E.STRIPS[r], 20) end
local function count(strip, sym)
  local n = 0
  for _, s in ipairs(strip) do if s == sym then n = n + 1 end end
  return n
end
for r = 1, 3 do eq("una manzana por tira "..r, count(E.STRIPS[r], "manzana"), 1) end

local idx, syms = E.spin(function() return 0 end)
eq("spin rng 0 índice", idx[1], 1)
eq("spin rng 0 símbolo", syms[1], E.STRIPS[1][1])
local idx2 = E.spin(function() return 0.999 end)
eq("spin rng alto índice", idx2[3], 20)

local win, color = E.doubleOrNothing("rojo", 5)
check("doble rojo gana", win and color == "rojo")
win, color = E.doubleOrNothing("rojo", 40)
check("doble rojo pierde", (not win) and color == "negro")
win = E.doubleOrNothing("negro", 52)
check("doble negro gana", win)

local rtp, hits = E.rtp()
print(string.format("RTP exacto %.4f, aciertos %.4f", rtp, hits))
check("RTP entre 0.70 y 0.85", rtp > 0.70 and rtp < 0.85, rtp)
check("aciertos razonables", hits > 0.15 and hits < 0.30, hits)

print(string.format("TOTAL %d PASS, %d FAIL", passed, failed))
os.exit(failed == 0 and 0 or 1)
