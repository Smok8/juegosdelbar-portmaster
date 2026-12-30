-- Harness SOLO copia de prueba: mando falso índices raw H700
-- A=4 B=5 Y=6 X=7 L1=8 R1=9 Select=10 Start=11.
io.stdout:setvbuf("no")
love.filesystem.write("ajustes.txt","sound=0\nseats=human,ai,off,off\nmode=rapido\ntimer=0\n")
love.filesystem.remove("partida.txt"); love.filesystem.remove("marcador.txt")
local pad={buttons={},hat="c",axes={0,0,0,0}}
local fake={}
function fake:getID() return 1 end
function fake:getName() return "RG40XX-H (fake)" end
function fake:getButtonCount() return 17 end
function fake:getAxisCount() return 4 end
function fake:getHatCount() return 1 end
function fake:isDown(...) for _,i in ipairs({...}) do if pad.buttons[i] then return true end end return false end
function fake:getHat() return pad.hat end
function fake:getAxis(i) return pad.axes[i] or 0 end
love.joystick.getJoysticks=function() return {fake} end
local fails,idx,waitT=0,1,0
local function log(...) print("[harness]",...) end
local function check(n,c,x) if c then log("PASS",n,x or "") else fails=fails+1; log("FAIL",n,x or "") end end
local function shot(n) if os.getenv("TRIVIAL_NOSHOT") then return end
  love.graphics.captureScreenshot(function(img) img:encode("png",n); log("shot",n) end) end
local A,B,X,Y,START,L1,R1=4,5,7,6,11,8,9
local function tap(i) pad.buttons[i]=true; love.joystickpressed(fake,i)
  pad.buttons[i]=false; love.joystickreleased(fake,i) end
local function st() return love.getStateForTest() end
local steps={}
local function step(when,act) steps[#steps+1]={when=when,act=act} end
local function tapStep(i) step(nil,function() tap(i) end) end
local function menuTo(prefix) step(nil,function()
  local labels,sel=st().menuLabels,st().menuSel
  for i,l in ipairs(labels) do if l:find("^"..prefix) then
    for _=1,(i-sel)%#labels do love.keypressed("down") end break end end
end) end
-- Juega turnos humanos respondiendo bien; IA sola.
local function humanTurn()
  step(function() local s=st()
      return s.state=="over" or (s.state=="game" and s.turn==1
        and (s.phase=="roll" or s.phase=="choose" or s.phase=="question")) end,
    function() local s=st()
      if s.state=="over" then return end
      if s.phase=="roll" then tap(A)
      elseif s.phase=="choose" then tap(A)
      elseif s.phase=="question" then
        local dist=(s.questionCorrect-s.questionSel)%4
        for _=1,dist do love.keypressed("down") end
        tap(A)
      end
    end)
end

step(nil,function() check("menu",st().state=="menu"); check("filas",st().menuCount>=10,tostring(st().menuCount)); shot("menu.png") end)
menuTo("Tema"); tapStep(R1)
step(nil,function() check("tema cicla",st().theme=="casino",st().theme) end)
menuTo("Asiento 3"); tapStep(R1) -- off->human? orden human,ai,off: off->human
step(nil,function() check("asiento3 humano",st().seats:find("human,ai,human")~=nil,st().seats) end)
menuTo("Asiento 3"); tapStep(R1); tapStep(R1) -- human->ai->off
step(nil,function() check("asiento3 vacio otra vez",st().seats=="human,ai,off,off",st().seats) end)
menuTo("Jugar"); tapStep(A)
step(function() return st().state=="game" end,function()
  check("partida 2 jugadores",st().players==2); shot("tablero.png") end)
-- Varios turnos hasta ver pregunta y reveal.
for _=1,14 do humanTurn() end
step(function() local s=st() return s.state=="over" or s.phase=="roll" end,function()
  shot("partida.png"); check("turnos jugados",true) end)
-- Pausa y guardar.
step(function() return st().state=="game" and st().phase=="roll" and st().turn==1 end,
  function() tap(START) end)
step(nil,function() check("pausa",st().state=="pause"); shot("pausa.png") end)
tapStep(B)
step(nil,function() check("seguir",st().state=="game") end)
tapStep(START)
step(nil,function() love.keypressed("down"); tap(A) end) -- guardar y menu
step(nil,function() check("menu tras guardar",st().state=="menu")
  check("hay continuar",st().menuLabels[1]:find("Continuar")~=nil,st().menuLabels[1]) end)
tapStep(A) -- continuar
step(nil,function() check("continuada",st().state=="game") end)
-- Jugar hasta terminar (rápido, humano siempre acierta; tope amplio).
for _=1,220 do humanTurn() end
step(function() return st().state=="over" end,function()
  check("partida terminada",st().winnerSeat>0,"ganador "..st().winnerSeat)
  shot("fin.png") end)
tapStep(A)
step(nil,function() check("vuelta menu",st().state=="menu")
  log(fails==0 and "DONE ALL PASS" or ("DONE FAILS "..fails))
  love.event.quit(fails==0 and 0 or 1) end)

local origUpdate=love.update
function love.update(dt)
  origUpdate(dt)
  local s=steps[idx]; if not s then return end
  if s.when and not s.when() then
    waitT=waitT+dt
    if waitT>30 then log("TIMEOUT paso",idx); love.event.quit(2) end
    return
  end
  waitT=0; idx=idx+1; s.act()
end
