-- LAN hasta 4 consolas, patrón del resto de Juegos del bar:
-- descubrimiento broadcast UDP + IP manual guardada; partida TCP
-- por líneas con el anfitrión de relé. El invitado manda su tiro
-- al anfitrión (THROW) y este, tras validar asiento, turno y
-- número de dardo, lo reparte a todos ya confirmado (DART); los
-- tiros del propio anfitrión y de la IA también salen como DART,
-- así cada consola puntúa sobre la misma secuencia.
-- Coordenadas x/y normalizadas con el centro de la diana en
-- (0,0) y radio 1: se acepta hasta 1.3 para que un dardo fuera
-- del tablero (o en la pared) viaje igual que uno dentro.
--   HELLO 1
--   LOBBY players=<1-4> ai=<0-3> mode=<modo>  (anfitrión -> invitados)
--   START you=<asiento> mode=<modo> seats=<H/A por asiento>
--   THROW player=<1-4> dart=<1-3> x=<coord> y=<coord>
--                                             (invitado -> anfitrión)
--   DART player=<1-4> dart=<1-3> x=<coord> y=<coord>
--                                             (anfitrión -> todos)
--   NEXT player=<1-4>   listo para la siguiente ronda/revancha
--   RESIGN player=<1-4>
-- decodeLine solo valida forma y rangos; que el tiro sea de su
-- turno y el dardo que toca lo comprueba el anfitrión, que es
-- quien lleva la partida.
local M = {}
M.TCP_PORT = 24286
M.UDP_PORT = 24287
M.MAGIC = "DIANA1"
M.MAX_COORD = 1.3

function M.encodeAnnounce(ip, port, mode, players)
  return string.format("%s ip=%s port=%d mode=%s players=%d",
    M.MAGIC, ip, port or M.TCP_PORT, mode or "501", players or 1)
end
function M.decodeAnnounce(data)
  if type(data) ~= "string" or data:sub(1, #M.MAGIC) ~= M.MAGIC then
    return nil
  end
  -- Tras el MAGIC tiene que venir un espacio: DIANA10 no es DIANA1.
  local after = data:sub(#M.MAGIC + 1, #M.MAGIC + 1)
  if after ~= "" and after ~= " " then return nil end
  local kv = {}
  for k, v in data:gmatch("(%w+)=([^%s]+)") do kv[k] = v end
  if not kv.ip then return nil end
  local a, b, c, d = kv.ip:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
  if not a then return nil end
  for _, octet in ipairs({ a, b, c, d }) do
    if tonumber(octet) > 255 then return nil end
  end
  if tonumber(a) == 127 or tonumber(a) == 0 then return nil end
  local port = M.TCP_PORT
  if kv.port ~= nil then
    if not kv.port:match("^%d+$") then return nil end
    port = tonumber(kv.port)
    if port < 1 or port > 65535 then return nil end
  end
  local players = 1
  if kv.players ~= nil then
    if not kv.players:match("^[1-4]$") then return nil end
    players = tonumber(kv.players)
  end
  local mode = kv.mode or "501"
  if not mode:match("^[%w_-]+$") then return nil end
  return { ip = kv.ip, port = port, mode = mode, players = players }
end

-- Coordenada decimal sin exponente ("-0.25", "1", ".5"), en rango.
local function parseCoord(s)
  if not s:match("^-?%d+%.?%d*$") and not s:match("^-?%.%d+$") then
    return nil
  end
  local n = tonumber(s)
  if not n or n < -M.MAX_COORD or n > M.MAX_COORD then return nil end
  return n
end

function M.decodeLine(line)
  if type(line) ~= "string" then return nil end
  line = line:gsub("\r$", "")
  if line == "HELLO 1" then return { type = "hello" } end
  local lp, la, lm = line:match(
    "^LOBBY players=([1-4]) ai=([0-3]) mode=([%w_-]+)$")
  if lp then
    -- Humanos + IA no pueden pasar de los 4 asientos.
    if tonumber(lp) + tonumber(la) > 4 then return nil end
    return { type = "lobby", players = tonumber(lp), ai = tonumber(la),
      mode = lm }
  end
  local you, mode, seats = line:match(
    "^START you=([1-4]) mode=([%w_-]+) seats=([HA]+)$")
  if you then
    if #seats < 2 or #seats > 4 then return nil end
    if tonumber(you) > #seats then return nil end
    return { type = "start", you = tonumber(you), mode = mode,
      seats = seats }
  end
  local tp, td, tx, ty = line:match(
    "^THROW player=([1-4]) dart=([1-3]) x=([^%s]+) y=([^%s]+)$")
  if tp then
    local x, y = parseCoord(tx), parseCoord(ty)
    if x and y then
      return { type = "throw", player = tonumber(tp),
        dart = tonumber(td), x = x, y = y }
    end
    return nil
  end
  local dp, dd, dx, dy = line:match(
    "^DART player=([1-4]) dart=([1-3]) x=([^%s]+) y=([^%s]+)$")
  if dp then
    local x, y = parseCoord(dx), parseCoord(dy)
    if x and y then
      return { type = "dart", player = tonumber(dp),
        dart = tonumber(dd), x = x, y = y }
    end
    return nil
  end
  local np = line:match("^NEXT player=([1-4])$")
  if np then return { type = "next", player = tonumber(np) } end
  local rp = line:match("^RESIGN player=([1-4])$")
  if rp then return { type = "resign", player = tonumber(rp) } end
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
