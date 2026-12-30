function love.conf(t)
  t.identity = "barcos"
  t.version = "11.5"
  t.window.title = "Hundir los barcos"
  t.window.width = 640
  t.window.height = 480
  t.window.resizable = false
  t.window.vsync = 1
  t.modules.physics = false
  t.modules.video = false
end
