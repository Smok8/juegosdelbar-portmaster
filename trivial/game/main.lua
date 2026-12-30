-- Trivial para PortMaster (v1, Smok). Juego propio en LÖVE,
-- español 640x480, estilo Juegos del bar, sin assets externos.
-- Tablero circular original, preguntas propias escritas para
-- este juego. 1-4 jugadores en la misma consola mezclando
-- humanos e IA. Controles raw H700 una sola fuente:
-- A=4 B=5 Y=6 X=7 L1=8 R1=9 Select=10 Start=11.
if jit then jit.off() end
local E = require("engine")
local QUESTIONS = require("questions")
local W,H = 640,480
local BTN={A=4,B=5,Y=6,X=7,L1=8,R1=9,SELECT=10,START=11}
local FAST = os.getenv("TRIVIAL_FAST") and 8 or 1
local fonts,sounds
local state="menu" -- menu|game|pause|over|stats
local opts={seats={"human","ai","off","off"},mode="clasico",timer=30,
  diff="mixta",level="medio",theme="bar",sound=true}
local THEMES={
 {id="bar",label="Bar de barrio",bg={0.13,0.16,0.22},panel={0.18,0.22,0.30},felt={0.16,0.35,0.28}},
 {id="casino",label="Casino",bg={0.10,0.20,0.16},panel={0.14,0.28,0.20},felt={0.08,0.42,0.24}},
 {id="noche",label="Noche de concurso",bg={0.08,0.08,0.20},panel={0.14,0.14,0.32},felt={0.16,0.16,0.42}},
 {id="papel",label="Papel y lápiz",bg={0.88,0.86,0.78},panel={0.94,0.92,0.84},felt={0.80,0.78,0.68}},
}
local PCOLORS={{0.92,0.30,0.28},{0.25,0.55,0.95},{0.30,0.80,0.40},{0.95,0.75,0.25}}
local players,turn,winner=nil,1,nil
local phase="roll" -- roll|rolling|choose|moving|question|reveal|aiturn
local die,dieAnim,dirSel=1,0,1
local moveAnim=nil
local question=nil -- {cat,q,answers,correct,sel,isHQ,timeLeft,aiPick}
local reveal=nil
local message=""
local used={} -- índices usados por categoría
local menuItems,menuSel={},1
local pauseSel=1
local timeNow,hatPrev,repeatTimer=0,"c",0
local particles,confetti={},{}
local statsAll={matches=0,wins={0,0,0,0}}
local bannerT=0

local function theme() for _,t in ipairs(THEMES) do if t.id==opts.theme then return t end end return THEMES[1] end
local function darkText() return opts.theme=="papel" end
local function ink(a) if darkText() then return {0.15,0.14,0.12,a or 1} end return {0.96,0.95,0.92,a or 1} end
local function dim(a) if darkText() then return {0.40,0.38,0.34,a or 1} end return {0.72,0.74,0.78,a or 1} end

-- Sonido sintetizado, nunca tumba el juego.
local function tone(freq,dur,kind,vol)
  local rate=22050; local n=math.floor(rate*dur)
  local sd=love.sound.newSoundData(n,rate,16,1)
  for i=0,n-1 do local t=i/rate; local env=math.max(0,1-t/dur)
    local v
    if kind=="noise" then v=(math.random()*2-1)*env
    elseif kind=="square" then v=((t*freq)%1<0.5 and 1 or -1)*env*0.6
    else v=math.sin(2*math.pi*freq*t)*env end
    sd:setSample(i,math.max(-1,math.min(1,v*(vol or 0.5)))) end
  return love.audio.newSource(sd,"static")
end
local function buildSounds()
  sounds={}
  local ok=pcall(function()
    sounds.die=tone(180,0.08,"noise",0.35)
    sounds.step=tone(520,0.06,"sine",0.35)
    sounds.select=tone(700,0.06,"sine",0.3)
    sounds.good=tone(880,0.25,"sine",0.5)
    sounds.bad=tone(160,0.35,"square",0.35)
    sounds.wedge=tone(1175,0.45,"sine",0.55)
    sounds.win=tone(1047,0.8,"sine",0.55)
    sounds.tick=tone(1000,0.04,"square",0.2)
  end)
  if not ok then sounds={} end
end
local function play(name)
  if not opts.sound or not sounds or not sounds[name] then return end
  pcall(function() sounds[name]:stop(); sounds[name]:play() end)
end

-- Persistencia ajustes/marcador/partida (patrón colección).
local function saveKV(file,tbl)
  local lines={}; for k,v in pairs(tbl) do lines[#lines+1]=k.."="..tostring(v) end
  pcall(love.filesystem.write,file,table.concat(lines,"\n").."\n")
end
local function loadKV(file)
  local out={}; local data=love.filesystem.read(file); if not data then return out end
  for line in data:gmatch("[^\n\r]+") do local k,v=line:match("^([^=]+)=(.*)$")
    if k then out[k]=v end end
  return out
end
local function saveOpts()
  saveKV("ajustes.txt",{seats=table.concat(opts.seats,","),mode=opts.mode,
    timer=opts.timer,diff=opts.diff,level=opts.level,theme=opts.theme,
    sound=opts.sound and 1 or 0})
end
local function loadOpts()
  local t=loadKV("ajustes.txt")
  if t.seats then local s={}; for x in t.seats:gmatch("[^,]+") do s[#s+1]=x end
    if #s==4 then opts.seats=s end end
  if t.mode then opts.mode=t.mode end
  if t.timer then opts.timer=tonumber(t.timer) or 30 end
  if t.diff then opts.diff=t.diff end
  if t.level then opts.level=t.level end
  if t.theme then opts.theme=t.theme end
  if t.sound then opts.sound=(t.sound=="1") end
end
local function saveStats()
  saveKV("marcador.txt",{matches=statsAll.matches,
    wins=table.concat(statsAll.wins,",")})
end
local function loadStats()
  local t=loadKV("marcador.txt")
  statsAll.matches=tonumber(t.matches) or 0
  if t.wins then local i=0; for x in t.wins:gmatch("[^,]+") do i=i+1
    statsAll.wins[i]=tonumber(x) or 0 end end
end
local function saveGame()
  if not players or winner then love.filesystem.remove("partida.txt"); return end
  local rows={}
  for _,p in ipairs(players) do
    local w=""; for i=1,6 do w=w..(p.wedges[i] and "1" or "0") end
    local st={}; for i=1,6 do st[#st+1]=p.stats[i].asked.."/"..p.stats[i].ok end
    rows[#rows+1]=table.concat({p.kind,p.seat,p.pos,w,p.asked,p.ok,
      p.bestStreak,table.concat(st,",")},";")
  end
  saveKV("partida.txt",{mode=opts.mode,timer=opts.timer,diff=opts.diff,
    level=opts.level,turn=turn,players=table.concat(rows,"|")})
end
local function hasSave() return love.filesystem.getInfo("partida.txt")~=nil end
local function loadGame()
  local t=loadKV("partida.txt"); if not t.players then return false end
  opts.mode=t.mode or opts.mode; opts.timer=tonumber(t.timer) or opts.timer
  opts.diff=t.diff or opts.diff; opts.level=t.level or opts.level
  players={}; used={}
  for row in t.players:gmatch("[^|]+") do
    local f={}; for x in row:gmatch("[^;]+") do f[#f+1]=x end
    local p=E.newPlayer(f[1],tonumber(f[2]) or #players+1)
    p.pos=tonumber(f[3]) or 0
    for i=1,6 do p.wedges[i]=(f[4]:sub(i,i)=="1") end
    p.asked=tonumber(f[5]) or 0; p.ok=tonumber(f[6]) or 0
    p.bestStreak=tonumber(f[7]) or 0
    local i=0; for a,b in (f[8] or ""):gmatch("(%d+)/(%d+)") do i=i+1
      if p.stats[i] then p.stats[i].asked=tonumber(a); p.stats[i].ok=tonumber(b) end end
    players[#players+1]=p
  end
  turn=math.min(tonumber(t.turn) or 1,#players); winner=nil
  phase="roll"; question=nil; state="game"
  message="Partida continuada. Tira el dado."
  return true
end

local function activePlayers()
  local n=0; for _,s in ipairs(opts.seats) do if s~="off" then n=n+1 end end
  return n
end
local function seatLabel(s) return s=="human" and "Humano" or s=="ai" and "IA" or "Vacío" end
local function playerName(p)
  if p.kind=="ai" then return "IA "..p.seat end
  return "Jugador "..p.seat
end
local function cur() return players and players[turn] end

local function buildMenu()
  menuItems={}
  if hasSave() then menuItems[#menuItems+1]={label="Continuar partida",act="continue"} end
  menuItems[#menuItems+1]={label="Jugar",act="play"}
  for i=1,4 do menuItems[#menuItems+1]={label="Asiento "..i..": "..seatLabel(opts.seats[i]),act="seat",seat=i} end
  menuItems[#menuItems+1]={label="Modo: "..(opts.mode=="rapido" and "Rápido (3 quesitos)" or "Clásico (6 quesitos)"),act="mode"}
  menuItems[#menuItems+1]={label="Temporizador: "..(opts.timer==0 and "Sin límite" or opts.timer.." s"),act="timer"}
  local dl={mixta="Mixta",facil="Fácil",media="Media",dificil="Difícil"}
  menuItems[#menuItems+1]={label="Preguntas: "..(dl[opts.diff] or opts.diff),act="diff"}
  local ll={facil="Fácil",medio="Medio",dificil="Difícil"}
  menuItems[#menuItems+1]={label="Nivel IA: "..(ll[opts.level] or opts.level),act="level"}
  menuItems[#menuItems+1]={label="Tema: "..theme().label,act="theme"}
  menuItems[#menuItems+1]={label="Sonido: "..(opts.sound and "Sí" or "No"),act="sound"}
  menuItems[#menuItems+1]={label="Estadísticas",act="stats"}
  if menuSel>#menuItems then menuSel=#menuItems end
end

local function startGame()
  if activePlayers()<1 then message="Deja al menos un asiento ocupado."; return end
  players={}; used={}
  for i,s in ipairs(opts.seats) do
    if s~="off" then players[#players+1]=E.newPlayer(s,i) end
  end
  turn=1; winner=nil; phase="roll"; question=nil; reveal=nil
  state="game"; bannerT=2
  message=playerName(cur())..": tira el dado con A."
  saveGame()
end

local function nextTurn()
  turn=turn%#players+1; phase="roll"; question=nil; reveal=nil
  message=playerName(cur())..": tira el dado con A."
  saveGame()
end

local function pickQuestion(cat)
  local list=QUESTIONS[E.CATS[cat].id]
  used[cat]=used[cat] or {}
  local pool={}
  local want={facil=1,media=2,dificil=3}
  for i,q in ipairs(list) do
    if not used[cat][i] and (opts.diff=="mixta" or q.d==want[opts.diff]) then
      pool[#pool+1]=i end
  end
  if #pool==0 then used[cat]={}; return pickQuestion(cat) end
  local idx=pool[math.random(#pool)]; used[cat][idx]=true
  local q=list[idx]
  local answers={q.a[1],q.a[2],q.a[3],q.a[4]}
  -- Barajar respuestas.
  for i=4,2,-1 do local j=math.random(i); answers[i],answers[j]=answers[j],answers[i] end
  local correct=1; for i,a in ipairs(answers) do if a==q.a[1] then correct=i end end
  return {cat=cat,q=q.q,answers=answers,correct=correct,sel=1,d=q.d,
          timeLeft=opts.timer>0 and opts.timer or nil,aiTimer=nil,aiPick=nil}
end

local function askQuestion(cell)
  question=pickQuestion(cell.cat); question.isHQ=(cell.kind=="hq")
  phase="question"
  local p=cur()
  if p.kind=="ai" then
    question.aiTimer=1.4/FAST
    if math.random()<E.aiChance(opts.level,question.d) then
      question.aiPick=question.correct
    else
      repeat question.aiPick=math.random(4) until question.aiPick~=question.correct
    end
    question.sel=question.aiPick
  end
end

local function burst(x,y,color,n)
  for _=1,n or 24 do
    particles[#particles+1]={x=x,y=y,vx=(math.random()-0.5)*220,
      vy=-math.random()*220-40,life=0.9,color=color}
  end
end

local function resolveAnswer(pick)
  local p=cur(); local correct=(pick==question.correct)
  local ev=E.answer(p,question.cat,correct,question.isHQ,opts.mode)
  reveal={pick=pick,correct=question.correct,event=ev,timer=2.2/FAST}
  phase="reveal"
  if ev=="win" then play("win")
  elseif ev=="wedge" then play("wedge"); burst(210,240,E.CATS[question.cat].color,36)
  elseif correct then play("good") else play("bad") end
  if ev=="win" then
    winner=p; statsAll.matches=statsAll.matches+1
    statsAll.wins[p.seat]=(statsAll.wins[p.seat] or 0)+1; saveStats()
    love.filesystem.remove("partida.txt")
    for _=1,90 do confetti[#confetti+1]={x=math.random(W),y=-math.random(200),
      vy=60+math.random()*120,vx=(math.random()-0.5)*40,
      color=E.CATS[math.random(6)].color,rot=math.random()*6} end
  else saveGame() end
end

local function landOn()
  local p=cur(); local cell=E.cell(p.pos)
  if cell.kind=="roll" then
    phase="roll"; message="¡Tira otra vez, "..playerName(p).."!"; play("good"); saveGame()
  else askQuestion(cell) end
end

local function doRoll()
  phase="rolling"; dieAnim=0.9/FAST; play("die")
end
local function finishRoll()
  die=math.random(6)
  local p=cur()
  if p.kind=="ai" then
    dirSel=E.aiDirection(p,die,opts.mode)
    phase="choose"; reveal=nil
    -- La IA muestra su elección un instante y se mueve sola.
    question=nil; phase="aimove"; dieAnim=0.8/FAST
  else
    dirSel=1; phase="choose"
    message="Salió un "..die..". Elige sentido con izquierda/derecha y A."
  end
end
local function doMove(dir)
  local p=cur()
  moveAnim={from=p.pos,steps=die,dir=dir,t=0,step=0}
  phase="moving"
end

local function menuCycle(item,dir)
  if item.act=="seat" then
    local order={"human","ai","off"}; local i=1
    for j,s in ipairs(order) do if s==opts.seats[item.seat] then i=j end end
    opts.seats[item.seat]=order[(i-1+dir)%3+1]
    if activePlayers()<1 then opts.seats[item.seat]="human" end
  elseif item.act=="mode" then opts.mode=opts.mode=="rapido" and "clasico" or "rapido"
  elseif item.act=="timer" then
    local vals={0,20,30,45}; local i=1
    for j,v in ipairs(vals) do if v==opts.timer then i=j end end
    opts.timer=vals[(i-1+dir)%#vals+1]
  elseif item.act=="diff" then
    local vals={"mixta","facil","media","dificil"}; local i=1
    for j,v in ipairs(vals) do if v==opts.diff then i=j end end
    opts.diff=vals[(i-1+dir)%#vals+1]
  elseif item.act=="level" then
    local vals={"facil","medio","dificil"}; local i=1
    for j,v in ipairs(vals) do if v==opts.level then i=j end end
    opts.level=vals[(i-1+dir)%#vals+1]
  elseif item.act=="theme" then
    local i=1; for j,t in ipairs(THEMES) do if t.id==opts.theme then i=j end end
    opts.theme=THEMES[(i-1+dir)%#THEMES+1].id
  elseif item.act=="sound" then opts.sound=not opts.sound
  else return end
  play("select"); saveOpts(); buildMenu()
end

local function press(action)
  if state=="menu" then
    if action=="up" then menuSel=menuSel>1 and menuSel-1 or #menuItems; play("select")
    elseif action=="down" then menuSel=menuSel<#menuItems and menuSel+1 or 1; play("select")
    elseif action=="left" then menuCycle(menuItems[menuSel],-1)
    elseif action=="right" then menuCycle(menuItems[menuSel],1)
    elseif action=="a" then
      local it=menuItems[menuSel]
      if it.act=="play" then startGame()
      elseif it.act=="continue" then loadGame()
      elseif it.act=="stats" then state="stats"
      else menuCycle(it,1) end
    end
  elseif state=="stats" then
    if action=="a" or action=="b" or action=="start" then state="menu"; buildMenu() end
  elseif state=="pause" then
    if action=="up" then pauseSel=pauseSel>1 and pauseSel-1 or 3
    elseif action=="down" then pauseSel=pauseSel<3 and pauseSel+1 or 1
    elseif action=="a" then
      if pauseSel==1 then state="game"
      elseif pauseSel==2 then saveGame(); state="menu"; buildMenu()
      else love.filesystem.remove("partida.txt"); state="menu"; buildMenu() end
    elseif action=="b" or action=="start" then state="game" end
  elseif state=="over" then
    if action=="a" then state="menu"; buildMenu()
    elseif action=="y" then startGame() end
  elseif state=="game" then
    if action=="start" then state="pause"; pauseSel=1; return end
    local p=cur(); if not p or p.kind~="human" then return end
    if phase=="roll" and action=="a" then doRoll()
    elseif phase=="choose" then
      if action=="left" then dirSel=-1; play("select")
      elseif action=="right" then dirSel=1; play("select")
      elseif action=="a" then doMove(dirSel) end
    elseif phase=="question" and question then
      if action=="up" then question.sel=question.sel>1 and question.sel-1 or 4; play("select")
      elseif action=="down" then question.sel=question.sel<4 and question.sel+1 or 1; play("select")
      elseif action=="a" then resolveAnswer(question.sel) end
    elseif phase=="reveal" and action=="a" and reveal then reveal.timer=0 end
  end
end

function love.joystickpressed(_,b)
  local pad=love.joystick.getJoysticks()[1]
  if pad and pad:isDown(BTN.SELECT) and b==BTN.START then love.event.quit(); return end
  if b==BTN.A then press("a") elseif b==BTN.B then press("b")
  elseif b==BTN.X then press("x") elseif b==BTN.Y then press("y")
  elseif b==BTN.L1 then press("left") elseif b==BTN.R1 then press("right")
  elseif b==BTN.START then press("start") end
end
function love.joystickreleased(_,_) end
function love.keypressed(k)
  local map={up="up",down="down",left="left",right="right",["return"]="a",
    escape="b",x="x",y="y",space="a"}
  if map[k] then press(map[k]) end
end

function love.load()
  math.randomseed(os.time()%2147483647)
  if os.getenv("TRIVIAL_SEED") then math.randomseed(tonumber(os.getenv("TRIVIAL_SEED"))) end
  fonts={title=love.graphics.newFont(40),big=love.graphics.newFont(24),
    mid=love.graphics.newFont(18),small=love.graphics.newFont(14),
    tiny=love.graphics.newFont(11)}
  buildSounds(); loadOpts(); loadStats(); buildMenu()
end

function love.update(dt)
  timeNow=timeNow+dt
  if bannerT>0 then bannerT=bannerT-dt end
  -- Cruceta con repetición suave.
  local pad=love.joystick.getJoysticks()[1]
  if pad then
    local hat=pad:getHat(1)
    local ax,ay=pad:getAxis(1) or 0,pad:getAxis(2) or 0
    local dir="c"
    if hat:find("u") or ay<-0.6 then dir="u"
    elseif hat:find("d") or ay>0.6 then dir="d"
    elseif hat:find("l") or ax<-0.6 then dir="l"
    elseif hat:find("r") or ax>0.6 then dir="r" end
    if dir~=hatPrev then
      hatPrev=dir; repeatTimer=0.35
      if dir=="u" then press("up") elseif dir=="d" then press("down")
      elseif dir=="l" then press("left") elseif dir=="r" then press("right") end
    elseif dir~="c" then
      repeatTimer=repeatTimer-dt
      if repeatTimer<=0 then repeatTimer=0.16
        if dir=="u" then press("up") elseif dir=="d" then press("down")
        elseif dir=="l" then press("left") elseif dir=="r" then press("right") end
      end
    end
  end
  for i=#particles,1,-1 do local q=particles[i]
    q.life=q.life-dt; q.x=q.x+q.vx*dt; q.y=q.y+q.vy*dt; q.vy=q.vy+500*dt
    if q.life<=0 then table.remove(particles,i) end end
  for _,c in ipairs(confetti) do c.y=c.y+c.vy*dt; c.x=c.x+c.vx*dt; c.rot=c.rot+dt*3
    if c.y>H+10 then c.y=-10 end end
  if state~="game" then return end
  local p=cur()
  if phase=="roll" and p and p.kind=="ai" then
    dieAnim=dieAnim-dt
    if dieAnim<=-0.7/FAST then dieAnim=0; doRoll() end
  elseif phase=="rolling" then
    dieAnim=dieAnim-dt; die=math.random(6)
    if dieAnim<=0 then finishRoll() end
  elseif phase=="aimove" then
    dieAnim=dieAnim-dt
    if dieAnim<=0 then doMove(dirSel) end
  elseif phase=="moving" and moveAnim then
    moveAnim.t=moveAnim.t+dt*FAST
    local stepDur=0.28
    while moveAnim.step<moveAnim.steps and moveAnim.t>=stepDur do
      moveAnim.t=moveAnim.t-stepDur; moveAnim.step=moveAnim.step+1
      p.pos=E.dest(moveAnim.from,moveAnim.step,moveAnim.dir); play("step")
    end
    if moveAnim.step>=moveAnim.steps then moveAnim=nil; landOn() end
  elseif phase=="question" and question then
    if question.timeLeft then
      local before=math.ceil(question.timeLeft)
      question.timeLeft=question.timeLeft-dt
      if math.ceil(question.timeLeft)<before and question.timeLeft<=5
        and question.timeLeft>0 then play("tick") end
      if question.timeLeft<=0 then resolveAnswer(0) end
    end
    if phase=="question" and p.kind=="ai" and question.aiTimer then
      question.aiTimer=question.aiTimer-dt
      if question.aiTimer<=0 then resolveAnswer(question.aiPick) end
    end
  elseif phase=="reveal" and reveal then
    reveal.timer=reveal.timer-dt
    if reveal.timer<=0 then
      local ev=reveal.event; reveal=nil; question=nil
      if ev=="win" then state="over"
      elseif ev=="wrong" or ev=="finalwrong" then nextTurn()
      else phase="roll"; message="¡Correcto! Tira otra vez, "..playerName(p).."."; saveGame() end
    end
  end
end

-- Dibujo.
local function setColor(c,a) love.graphics.setColor(c[1],c[2],c[3],a or c[4] or 1) end
local function text(s,x,y,font,color,align,w)
  love.graphics.setFont(font); setColor(color)
  if align then love.graphics.printf(s,x,y,w or 200,align)
  else love.graphics.print(s,x,y) end
end
local function wrap(s,font,w)
  local _,lines=font:getWrap(s,w); return lines
end
local function cellPos(i)
  local ang=(i/36)*math.pi*2-math.pi/2
  return 205+math.cos(ang)*168,240+math.sin(ang)*168,ang
end
local function drawWedges(x,y,r,p)
  for i=1,6 do
    local a1=(i-1)/6*math.pi*2-math.pi/2; local a2=i/6*math.pi*2-math.pi/2
    if p and p.wedges[i] then setColor(E.CATS[i].color)
    else setColor({0.35,0.36,0.40},0.85) end
    love.graphics.arc("fill",x,y,r,a1+0.04,a2-0.04)
  end
  setColor(theme().panel); love.graphics.circle("fill",x,y,r*0.38)
  setColor(ink()); love.graphics.circle("line",x,y,r*0.38)
end
local function drawBoard()
  local th=theme()
  setColor(th.felt); love.graphics.circle("fill",205,240,196)
  setColor(ink(0.5)); love.graphics.circle("line",205,240,196)
  for i=0,35 do
    local x,y=cellPos(i); local c=E.cell(i)
    local isDest=false
    if phase=="choose" and cur() then
      isDest=(i==E.dest(cur().pos,die,dirSel))
    end
    if c.kind=="roll" then setColor({0.95,0.94,0.90})
    else setColor(E.CATS[c.cat].color) end
    local r=c.kind=="hq" and 21 or 16
    if isDest then r=r+3+math.sin(timeNow*8)*1.5 end
    love.graphics.circle("fill",x,y,r)
    setColor({0.10,0.10,0.12},0.75); love.graphics.circle("line",x,y,r)
    if c.kind=="hq" then
      text("Q",x-6,y-9,fonts.small,{1,1,1})
    elseif c.kind=="roll" then
      text("+",x-5,y-10,fonts.mid,{0.2,0.2,0.2})
    end
  end
  -- Centro: quesito grande del jugador en turno.
  drawWedges(205,240,58,cur())
  text("TRIVIAL",145,286,fonts.big,ink(),"center",120)
  -- Peones.
  if players then
    for idx,p in ipairs(players) do
      local x,y=cellPos(p.pos)
      local off=(idx-1)*11-16
      local hop=0
      if phase=="moving" and p==cur() then hop=math.abs(math.sin(timeNow*14))*7 end
      setColor({0,0,0},0.35); love.graphics.circle("fill",x+off+2,y+8,10)
      setColor(PCOLORS[p.seat]); love.graphics.circle("fill",x+off,y-hop,11)
      setColor({1,1,1}); love.graphics.circle("line",x+off,y-hop,11)
      text(tostring(p.seat),x+off-4,y-hop-8,fonts.small,{1,1,1})
      if p==cur() and state=="game" then
        setColor({1,1,1},0.65+0.35*math.sin(timeNow*6))
        love.graphics.circle("line",x+off,y-hop,15)
      end
    end
  end
end
local function drawDie(x,y,val,size)
  size=size or 54
  setColor({0,0,0},0.35); love.graphics.rectangle("fill",x+3,y+4,size,size,10,10)
  setColor({0.97,0.96,0.93}); love.graphics.rectangle("fill",x,y,size,size,10,10)
  setColor({0.15,0.15,0.18}); love.graphics.rectangle("line",x,y,size,size,10,10)
  local pts={ [1]={{.5,.5}},[2]={{.28,.28},{.72,.72}},
    [3]={{.25,.25},{.5,.5},{.75,.75}},
    [4]={{.28,.28},{.72,.28},{.28,.72},{.72,.72}},
    [5]={{.25,.25},{.75,.25},{.5,.5},{.25,.75},{.75,.75}},
    [6]={{.28,.22},{.72,.22},{.28,.5},{.72,.5},{.28,.78},{.72,.78}} }
  setColor({0.15,0.15,0.18})
  for _,q in ipairs(pts[val] or pts[1]) do
    love.graphics.circle("fill",x+q[1]*size,y+q[2]*size,size*0.09) end
end
local function drawPanel()
  local th=theme()
  setColor(th.panel); love.graphics.rectangle("fill",408,0,232,480)
  text("TRIVIAL",408,10,fonts.big,ink(),"center",232)
  if not players then return end
  local y=52
  for _,p in ipairs(players) do
    if p==cur() and state=="game" then
      setColor(PCOLORS[p.seat],0.28)
      love.graphics.rectangle("fill",416,y-4,216,64,8,8) end
    setColor(PCOLORS[p.seat]); love.graphics.circle("fill",432,y+12,10)
    text(playerName(p),448,y,fonts.mid,ink())
    drawWedges(452,y+40,15,p)
    text(E.wedgeCount(p).."/"..E.needed(opts.mode).." quesitos, "..
      p.ok.."/"..p.asked.." aciertos",466,y+32,fonts.tiny,dim())
    y=y+70
  end
  -- Leyenda categorías.
  y=math.max(y+4,340)
  for i,c in ipairs(E.CATS) do
    setColor(c.color); love.graphics.rectangle("fill",424,y,14,14,3,3)
    text(c.name,444,y-2,fonts.tiny,ink()); y=y+18
  end
end
local function drawQuestion()
  local c=E.CATS[question.cat]
  setColor({0,0,0},0.55); love.graphics.rectangle("fill",0,0,W,H)
  setColor(theme().panel); love.graphics.rectangle("fill",55,42,530,396,16,16)
  setColor(c.color); love.graphics.rectangle("fill",55,42,530,54,16,16)
  love.graphics.rectangle("fill",55,80,530,16)
  local title=c.name..(question.isHQ and
    (E.complete(cur(),opts.mode) and " · ¡PREGUNTA FINAL!" or " · ¡QUESITO!") or "")
  text(title,70,56,fonts.big,{1,1,1})
  if question.timeLeft then
    local frac=math.max(0,question.timeLeft/opts.timer)
    setColor({0,0,0},0.35); love.graphics.rectangle("fill",70,104,500,10,5,5)
    setColor(frac>0.35 and {0.35,0.85,0.45} or {0.92,0.35,0.30})
    love.graphics.rectangle("fill",70,104,500*frac,10,5,5)
    text(math.ceil(question.timeLeft).." s",520,116,fonts.small,dim())
  end
  local lines=wrap(question.q,fonts.big,490)
  local y=126
  for _,l in ipairs(lines) do text(l,75,y,fonts.big,ink()); y=y+30 end
  y=math.max(y+10,238)
  for i,a in ipairs(question.answers) do
    local bg={0.28,0.31,0.38}
    if darkText() then bg={0.86,0.84,0.76} end
    if phase=="reveal" and reveal then
      if i==reveal.correct then bg={0.25,0.70,0.35}
      elseif i==reveal.pick then bg={0.85,0.32,0.30} end
    elseif i==question.sel then bg=c.color end
    setColor(bg); love.graphics.rectangle("fill",75,y,490,40,9,9)
    text(string.char(64+i)..".  "..a,92,y+9,fonts.mid,
      (i==question.sel or phase=="reveal") and {1,1,1} or ink())
    y=y+48
  end
  if phase=="reveal" and reveal then
    local msg={win="¡PARTIDA GANADA!",wedge="¡QUESITO CONSEGUIDO!",
      correct="¡Correcto! Sigues tirando.",wrong="Fallo. Turno siguiente.",
      finalwrong="Fallo en la final. Sigue intentándolo."}
    text(msg[reveal.event] or "",70,404,fonts.big,ink(),"center",500)
  elseif cur().kind=="ai" then
    text(playerName(cur()).." está pensando…",70,404,fonts.mid,dim(),"center",500)
  else
    text("Cruceta elegir · A responder",70,408,fonts.small,dim(),"center",500)
  end
end
local function drawMenu()
  local th=theme(); setColor(th.bg); love.graphics.rectangle("fill",0,0,W,H)
  -- Rueda decorativa.
  local fake={wedges={true,true,true,true,true,true}}
  drawWedges(104,104,64,fake)
  text("TRIVIAL",190,52,fonts.title,ink())
  text("El juego de preguntas del bar",192,102,fonts.mid,dim())
  local total=0; for _,c in ipairs(E.CATS) do total=total+#QUESTIONS[c.id] end
  text(total.." preguntas en español · 1-4 jugadores",192,128,fonts.small,dim())
  local y=170
  for i,it in ipairs(menuItems) do
    if i==menuSel then setColor({0.95,0.75,0.25},0.30)
      love.graphics.rectangle("fill",52,y-3,536,25,7,7) end
    text((i==menuSel and "> " or "  ")..it.label,64,y,fonts.mid,ink())
    y=y+22
  end
  text("Cruceta mover · Izquierda/derecha cambiar · A elegir · Select+Start salir",
    40,452,fonts.small,dim(),"center",560)
  if message~="" then text(message,40,428,fonts.small,{0.95,0.55,0.40},"center",560) end
end
local function drawStats()
  setColor(theme().bg); love.graphics.rectangle("fill",0,0,W,H)
  text("ESTADÍSTICAS",40,28,fonts.title,ink())
  text("Partidas terminadas: "..statsAll.matches,44,92,fonts.big,ink())
  local y=140
  for i=1,4 do
    setColor(PCOLORS[i]); love.graphics.circle("fill",60,y+10,11)
    text("Asiento "..i..": "..(statsAll.wins[i] or 0).." victorias",
      82,y,fonts.big,ink()); y=y+42
  end
  if players then
    y=y+16; text("Esta partida, por categoría:",44,y,fonts.big,ink()); y=y+40
    for _,p in ipairs(players) do
      text(playerName(p).." · racha máxima "..p.bestStreak,44,y,fonts.mid,ink()); y=y+26
      for i,c in ipairs(E.CATS) do
        setColor(c.color); love.graphics.rectangle("fill",60,y+2,12,12,3,3)
        text(c.name..": "..p.stats[i].ok.."/"..p.stats[i].asked,
          80,y,fonts.small,ink()); y=y+18
      end
      y=y+8
    end
  end
  text("A o B volver",40,448,fonts.small,dim())
end
function love.draw()
  local th=theme(); setColor(th.bg); love.graphics.rectangle("fill",0,0,W,H)
  if state=="menu" then drawMenu(); return end
  if state=="stats" then drawStats(); return end
  drawBoard(); drawPanel()
  -- Dado y mensaje bajo el tablero.
  if phase=="rolling" or phase=="choose" or phase=="aimove" then
    drawDie(178,392,die,54)
  elseif phase=="roll" and cur() then
    drawDie(178,392,1,54)
  end
  if phase=="choose" and cur() then
    for _,dir in ipairs({-1,1}) do
      local cell=E.cell(E.dest(cur().pos,die,dir))
      local label=dir<0 and "< Izquierda" or "Derecha >"
      local what=cell.kind=="roll" and "tira otra vez" or
        (E.CATS[cell.cat].name..(cell.kind=="hq" and " (quesito)" or ""))
      text(label..": "..what,20,dir<0 and 18 or 40,fonts.small,
        dir==dirSel and {1,0.9,0.4} or dim())
    end
  end
  text(message,14,452,fonts.small,ink(),"left",390)
  if bannerT>0 and players then
    setColor({0,0,0},0.45); love.graphics.rectangle("fill",90,196,460,74,14,14)
    text("¡A por los quesitos!",90,216,fonts.big,{1,1,1},"center",460)
  end
  for _,q in ipairs(particles) do setColor(q.color,math.max(0,q.life))
    love.graphics.circle("fill",q.x,q.y,4) end
  if question and (phase=="question" or phase=="reveal") then drawQuestion() end
  if state=="pause" then
    setColor({0,0,0},0.62); love.graphics.rectangle("fill",0,0,W,H)
    setColor(theme().panel); love.graphics.rectangle("fill",170,130,300,220,16,16)
    text("PAUSA",170,150,fonts.big,ink(),"center",300)
    local items={"Seguir jugando","Guardar y salir al menú","Abandonar partida"}
    for i,s in ipairs(items) do
      if i==pauseSel then setColor({0.95,0.75,0.25},0.35)
        love.graphics.rectangle("fill",190,198+(i-1)*44,260,36,8,8) end
      text(s,190,206+(i-1)*44,fonts.mid,ink(),"center",260)
    end
  elseif state=="over" and winner then
    setColor({0,0,0},0.55); love.graphics.rectangle("fill",0,0,W,H)
    drawWedges(320,170,76,winner)
    text("¡"..playerName(winner).." GANA!",70,262,fonts.title,{1,1,1},"center",500)
    text(winner.ok.."/"..winner.asked.." aciertos · racha máxima "..
      winner.bestStreak,70,318,fonts.big,{1,1,1},"center",500)
    -- Mini estadísticas por categoría del ganador.
    local y=356
    for i,c in ipairs(E.CATS) do
      local x=70+(i-1)%3*170; local yy=y+math.floor((i-1)/3)*26
      setColor(c.color); love.graphics.rectangle("fill",x,yy+2,12,12,3,3)
      text(c.short.." "..winner.stats[i].ok.."/"..winner.stats[i].asked,
        x+18,yy,fonts.small,{1,1,1})
    end
    text("A menú · Y revancha",70,430,fonts.mid,{1,1,1},"center",500)
  end
  for _,c in ipairs(confetti) do setColor(c.color,0.9)
    love.graphics.push(); love.graphics.translate(c.x,c.y); love.graphics.rotate(c.rot)
    love.graphics.rectangle("fill",-5,-3,10,6); love.graphics.pop() end
end

-- Gancho de pruebas (harness con mando falso).
function love.getStateForTest()
  local labels={}; for _,it in ipairs(menuItems) do labels[#labels+1]=it.label end
  local wedges={}
  if players then for _,p in ipairs(players) do
    wedges[#wedges+1]=E.wedgeCount(p) end end
  return {state=state,phase=phase,menuSel=menuSel,menuLabels=labels,
    menuCount=#menuItems,theme=opts.theme,mode=opts.mode,
    seats=table.concat(opts.seats,","),turn=turn,die=die,
    players=players and #players or 0,wedges=wedges,
    questionCat=question and question.cat or 0,
    questionCorrect=question and question.correct or 0,
    questionSel=question and question.sel or 0,
    revealEvent=reveal and reveal.event or "",
    winnerSeat=winner and winner.seat or 0,message=message,
    pos=cur() and cur().pos or -1}
end
