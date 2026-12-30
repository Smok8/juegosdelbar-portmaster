-- LAN 2 consolas, patrón del resto de Juegos del bar:
-- descubrimiento broadcast UDP + IP manual guardada; partida TCP
-- por líneas con el anfitrión de árbitro. Tableros ocultos: el
-- invitado manda su flota solo al anfitrión (FLEET) para validar
-- disparos; el anfitrión nunca manda la suya, solo resultados.
--   HELLO 1
--   LOBBY players=<1-2> repeat=<0|1>        (anfitrión -> invitado)
--   START you=2 repeat=<0|1> starter=1
--   FLEET player=<p> fleet=<codificada>     (invitado -> anfitrión)
--   READY player=<p>                        (flota colocada)
--   BEGIN starter=1                         (ambas flotas listas)
--   SHOT player=<p> x=<1-10> y=<1-10>       (invitado -> anfitrión)
--   RESULT shooter=<p> x= y= result=miss|hit|sunk ship=<0-5>
--          cells=<x,y;x,y|- > winner=<0-2> next=<1-2>
--   NEXT player=<p>   revancha
--   RESIGN player=<p>
-- El anfitrión valida flota, turno, coordenadas y no repetir.
local M = {}
M.TCP_PORT = 24294
M.UDP_PORT = 24295
M.MAGIC = "BARCOS1"

function M.encodeAnnounce(ip, port, players)
  return string.format("%s ip=%s port=%d players=%d",
    M.MAGIC, ip, port, players)
end
function M.decodeAnnounce(data)
  if type(data) ~= "string" or data:sub(1, #M.MAGIC) ~= M.MAGIC then
    return nil
  end
  local kv = {}
  for k, v in data:gmatch("(%w+)=([^%s]+)") do kv[k] = v end
  if not kv.ip or not kv.ip:match("^%d+%.%d+%.%d+%.%d+$") then return nil end
  if kv.ip:match("^127%.") then return nil end
  return { ip = kv.ip, port = tonumber(kv.port) or M.TCP_PORT,
    players = tonumber(kv.players) or 1 }
end

function M.decodeLine(line)
  if type(line) ~= "string" then return nil end
  line = line:gsub("\r$", "")
  local lp, lr = line:match("^LOBBY players=([1-2]) repeat=([01])$")
  if lp then return { type = "lobby", players = tonumber(lp),
    repeatHit = lr == "1" } end
  local you, rep, starter = line:match(
    "^START you=([1-2]) repeat=([01]) starter=([1-2])$")
  if you then return { type = "start", you = tonumber(you),
    repeatHit = rep == "1", starter = tonumber(starter) } end
  local fp, fleet = line:match("^FLEET player=([1-2]) fleet=([%d,;hv]+)$")
  if fp then return { type = "fleet", player = tonumber(fp),
    fleet = fleet } end
  local rp = line:match("^READY player=([1-2])$")
  if rp then return { type = "ready", player = tonumber(rp) } end
  local bs = line:match("^BEGIN starter=([1-2])$")
  if bs then return { type = "begin", starter = tonumber(bs) } end
  local sp, sx, sy = line:match("^SHOT player=([1-2]) x=(%d+) y=(%d+)$")
  if sp and tonumber(sx) >= 1 and tonumber(sx) <= 10
    and tonumber(sy) >= 1 and tonumber(sy) <= 10 then
    return { type = "shot", player = tonumber(sp),
      x = tonumber(sx), y = tonumber(sy) }
  end
  local sh, rx, ry, result, ship, cells, winner, nxt = line:match(
    "^RESULT shooter=([1-2]) x=(%d+) y=(%d+) result=(%a+) "
    .. "ship=([0-5]) cells=([%d,;-]+) winner=([0-2]) next=([1-2])$")
  if sh and (result == "miss" or result == "hit" or result == "sunk") then
    local cellList = {}
    if cells ~= "-" then
      for part in (cells .. ";"):gmatch("([^;]*);") do
        local cx, cy = part:match("^(%d+),(%d+)$")
        if not cx then return nil end
        cellList[#cellList + 1] = { x = tonumber(cx), y = tonumber(cy) }
      end
    end
    return { type = "result", shooter = tonumber(sh), x = tonumber(rx),
      y = tonumber(ry), result = result, ship = tonumber(ship),
      cells = cellList, winner = tonumber(winner),
      next = tonumber(nxt) }
  end
  local np = line:match("^NEXT player=([1-2])$")
  if np then return { type = "next", player = tonumber(np) } end
  local gp = line:match("^RESIGN player=([1-2])$")
  if gp then return { type = "resign", player = tonumber(gp) } end
  if line == "HELLO 1" then return { type = "hello" } end
  return nil
end

function M.broadcastOf(ip)
  local a, b, c = ip:match("^(%d+)%.(%d+)%.(%d+)%.%d+$")
  if not a then return "255.255.255.255" end
  return a .. "." .. b .. "." .. c .. ".255"
end

local socket = nil
function M.socket()
  if socket then return socket end
  local ok, s = pcall(require, "socket")
  if ok then socket = s end
  return socket
end
function M.localIp()
  local s = M.socket()
  if not s then return nil end
  local u = s.udp()
  if not u then return nil end
  local ok = u:setpeername("8.8.8.8", 80)
  local ip = ok and u:getsockname() or nil
  u:close()
  if ip and not ip:match("^127%.") and ip ~= "0.0.0.0" then return ip end
  local name = s.dns and s.dns.gethostname()
  if name then
    local resolved = s.dns.toip(name)
    if resolved and not resolved:match("^127%.") then return resolved end
  end
  return nil
end
return M
