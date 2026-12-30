function love.conf(t)
  t.identity = "trivial"
  t.version = "11.5"
  t.window.title = "Trivial"
  t.window.width = 640
  t.window.height = 480
  t.window.resizable = false
  t.window.vsync = 1
  t.modules.physics = false
  t.modules.video = false
end
