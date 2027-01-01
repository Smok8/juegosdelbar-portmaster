-- Harness SOLO copia de prueba: mando falso raw H700
-- A=4 B=5 Y=6 X=7 L1=8 R1=9 Select=10 Start=11.
io.stdout:setvbuf("no")
love.filesystem.write("miniguay.txt",
  "credits=1000\nbetIdx=1\nbank=0\nsound=0\nspins=0\nwon=0\nbiggest=0\njackpots=0\n")
local pad = { buttons = {}, hat = "c" }
local fake = {}
function fake:getID() return 1 end
function fake:getName() return "RG40XX-H (fake)" end
function fake:getButtonCount() return 17 end
function fake:getAxisCount() return 4 end
function fake:getHatCount() return 1 end
function fake:isDown(...)
  for _, i in ipairs({...}) do if pad.buttons[i] then return true end end
  return false
end
function fake:getHat() return pad.hat end
function fake:getAxis() return 0 end
love.joystick.getJoysticks = function() return { fake } end

local fails, t, idx = 0, 0, 1
local function check(name, cond, extra)
  if cond then print("[harness] PASS", name, extra or "")
  else fails = fails + 1; print("[harness] FAIL", name, extra or "") end
end
local function shot(name)
  if os.getenv("MINIGUAY_NOSHOT") then return end
  love.graphics.captureScreenshot(function(img)
    img:encode("png", name); print("[harness] shot", name)
  end)
end
local A, B, Y, X, L1, START = 4, 5, 6, 7, 8, 11
local function tap(i)
  pad.buttons[i] = true; love.joystickpressed(fake, i)
  pad.buttons[i] = false; love.joystickreleased(fake, i)
end
local function st() return love.getStateForTest() end
local steps = {}
local function step(when, act) steps[#steps+1] = { when=when, act=act } end
local function idle() return st().phase == "idle" or st().phase == "win" end

step(nil, function()
  check("menu inicial", st().state == "menu", st().state)
  shot("menu.png")
  tap(A)
  check("entra a juego", st().state == "game", st().state)
  shot("maquina.png")
end)
-- apuesta con X: 25 -> 50
step(nil, function()
  tap(X); check("apuesta 50", st().bet == 50, st().bet)
  tap(X); tap(X); check("apuesta vuelve a 25", st().bet == 25, st().bet)
end)
step(nil, function() pad.hat = "r" end)
step(nil, function()
  pad.hat = "c"
  check("cruceta derecha apuesta 50", st().bet == 50, st().bet)
  pad.hat = "l"
end)
step(nil, function()
  pad.hat = "c"
  check("cruceta izquierda apuesta 25", st().bet == 25, st().bet)
end)
-- tirada forzada premio gordo
step(nil, function()
  love.forceForTest({19,19,19}, {"manzana","manzana","manzana"})
  tap(A)
  check("girando", st().phase == "spinning", st().phase)
  check("créditos descontados", st().credits == 975, st().credits)
end)
step(function() return st().phase == "win" end, function()
  check("premio gordo 5000", st().win == 5000, st().win)
  check("jackpot contado", st().stats.jackpots == 1, st().stats.jackpots)
  shot("premio.png")
  tap(Y)
  check("doble o nada", st().phase == "double", st().phase)
  shot("doble.png")
end)
step(nil, function()
  love.forceForTest(nil, nil, 5) -- carta roja
  tap(Y)
  check("doble ganado 10000", st().win == 10000, st().win)
  tap(B)
  check("cobrado a bandeja", st().bank == 10000 and st().win == 0, st().bank)
  tap(L1)
  check("bandeja a créditos", st().credits == 10975 and st().bank == 0, st().credits)
end)
-- tirada sin premio
step(nil, function()
  love.forceForTest({2,1,1}, {"limon","limon","naranja"})
  tap(A)
end)
step(function() return idle() and st().stats.spins == 2 end, function()
  check("sin premio idle", st().phase == "idle", st().phase)
  tap(START)
  check("pausa", st().state == "pause", st().state)
  shot("pausa.png")
  tap(B)
  check("vuelve de pausa", st().state == "game", st().state)
end)
-- ayuda desde menú
step(nil, function()
  tap(START)
  love.keypressed("down"); love.keypressed("down")
  tap(A)
  check("vuelve a menú", st().state == "menu", st().state)
  love.keypressed("down")
  tap(A)
  check("ayuda", st().state == "help", st().state.." sel="..st().menuSel)
  shot("ayuda.png")
  tap(B)
  check("ayuda vuelve", st().state == "menu", st().state)
end)

local baseUpdate, baseDraw = love.update, love.draw
local shotWait = 0
function love.update(dt)
  baseUpdate(dt)
  t = t + dt
  if idx <= #steps then
    local s = steps[idx]
    if not s.when or s.when() then
      idx = idx + 1
      local ok, err = pcall(s.act)
      if not ok then check("paso "..(idx-1), false, err) end
    end
  elseif shotWait < 0.4 then
    shotWait = shotWait + dt
  else
    print(fails == 0 and "[harness] DONE ALL PASS" or "[harness] DONE FAILS="..fails)
    love.event.quit(fails == 0 and 0 or 1)
  end
  if t > 30 then print("[harness] TIMEOUT"); love.event.quit(2) end
end
