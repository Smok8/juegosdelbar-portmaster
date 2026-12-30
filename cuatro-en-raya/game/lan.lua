-- LAN entre dos consolas, patrón del Ajedrez/Damas de HeyPuter:
-- descubrimiento broadcast UDP + IP manual guardada; partida TCP por líneas.
--   HELLO 1
--   START color=<invitado> tc=<reloj> starter=<r|y>
--   MOVE <columna 1-7> <relojR> <relojY>
--   RESIGN | DRAW | DRAWACCEPT | DRAWDECLINE | REMATCH | END r motivo
-- Cada lado valida la columna con su motor antes de aplicarla.
local M = {}
M.TCP_PORT = 24254
M.UDP_PORT = 24255
M.MAGIC = "CUATROENRAYA1"
function M.encodeAnnounce(ip, port, tcId, hostColor)
  return string.format("%s ip=%s port=%d tc=%s color=%s",
    M.MAGIC, ip, port, tcId, hostColor)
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
    tc = kv.tc or "sin", hostColor = kv.color == "y" and "y" or "r" }
end
function M.encodeMove(col, clockR, clockY)
  return string.format("MOVE %d %.2f %.2f", col, clockR or 0, clockY or 0)
end
function M.decodeLine(line)
  if type(line) ~= "string" then return nil end
  line = line:gsub("\r$", "")
  local col, cr, cy = line:match("^MOVE ([1-7]) ([%d%.]+) ([%d%.]+)$")
  if col then
    return { type = "move", col = tonumber(col),
      clockR = tonumber(cr), clockY = tonumber(cy) }
  end
  local color, tc, starter =
    line:match("^START color=([ry]) tc=([^%s]+) starter=([ry])$")
  if color then
    return { type = "start", color = color, tc = tc, starter = starter }
  end
  local result, reason = line:match("^END ([^%s]+) ([^%s]+)$")
  if result then return { type = "end", result = result, reason = reason } end
  local simple = { HELLO = "hello", RESIGN = "resign", DRAW = "draw",
    DRAWACCEPT = "drawaccept", DRAWDECLINE = "drawdecline",
    REMATCH = "rematch" }
  local word = line:match("^(%u+)")
  if word and simple[word] then return { type = simple[word] } end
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
