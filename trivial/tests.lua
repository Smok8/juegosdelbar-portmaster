-- Tests motor + preguntas (lua tests.lua desde trivial/)
package.path="game/?.lua;"..package.path
math.randomseed(42)
local E=require("engine")
local fails=0
local function check(n,c) if c then print("PASS",n) else fails=fails+1; print("FAIL",n) end end
-- Tablero
local hq,roll,cat=0,0,0
for i=0,35 do local c=E.cell(i)
  if c.kind=="hq" then hq=hq+1 elseif c.kind=="roll" then roll=roll+1 else cat=cat+1 end end
check("6 sedes",hq==6); check("6 tira otra vez",roll==6); check("24 categoria",cat==24)
for k=0,5 do check("sede cat "..(k+1),E.cell(k*6).cat==k+1) end
check("dest vuelta",E.dest(34,4,1)==2 and E.dest(2,4,-1)==34)
-- Quesitos y victoria
local p=E.newPlayer("human",1)
check("wedge",E.answer(p,1,true,true,"clasico")=="wedge" and p.wedges[1])
check("correct repite",E.answer(p,1,true,false,"clasico")=="correct")
check("wrong",E.answer(p,2,false,false,"clasico")=="wrong" and p.streak==0)
for i=2,6 do E.answer(p,i,true,true,"clasico") end
check("completo clasico",E.complete(p,"clasico"))
check("final wrong",E.answer(p,3,false,true,"clasico")=="finalwrong")
check("win",E.answer(p,3,true,true,"clasico")=="win")
local q=E.newPlayer("ai",2)
for i=1,3 do E.answer(q,i,true,true,"rapido") end
check("rapido 3 basta",E.complete(q,"rapido") and not E.complete(q,"clasico"))
check("stats",p.asked==10 and p.ok==8 and p.stats[1].asked==2)
-- IA dirección busca sede que falta
local r=E.newPlayer("ai",3); r.pos=4 -- +2=6 sede hist, -2=2 cat
check("IA va a sede",E.aiDirection(r,2,"clasico")==1)
r.wedges[2]=true
local d=E.aiDirection(r,2,"clasico"); check("IA dir valida",d==1 or d==-1)
-- Probabilidades ordenadas
check("IA prob orden",E.aiChance("dificil",1)>E.aiChance("medio",2)
  and E.aiChance("medio",2)>E.aiChance("facil",3))
-- Simulación: IA difícil acierta más que fácil en 2000 preguntas
local function sim(level) local ok=0
  for _=1,2000 do if math.random()<E.aiChance(level,math.random(3)) then ok=ok+1 end end
  return ok end
check("sim dificil>facil",sim("dificil")>sim("facil"))
-- Preguntas (si ya están ensambladas)
local ok,Q=pcall(require,"questions")
if ok then
  local total=0
  for _,c in ipairs(E.CATS) do
    local list=Q[c.id]; check("preguntas "..c.id.." >=60",list and #list>=60)
    local seen={}; local byD={0,0,0}
    for _,qq in ipairs(list or {}) do
      total=total+1; byD[qq.d]=byD[qq.d]+1
      if seen[qq.q] then check("duplicada "..qq.q,false) end
      seen[qq.q]=true
      if #qq.a~=4 then check("4 respuestas",false) end
      local ans={}; for _,a in ipairs(qq.a) do
        if ans[a] then check("respuesta repetida en: "..qq.q,false) end
        ans[a]=true end
    end
    check("dificultades "..c.id,byD[1]>=15 and byD[2]>=15 and byD[3]>=15)
  end
  print("TOTAL preguntas",total)
  check("total >=360",total>=360)
else print("SKIP preguntas (aun no ensambladas)") end
print(fails==0 and "ALL PASS" or ("FAILS "..fails))
os.exit(fails==0 and 0 or 1)
