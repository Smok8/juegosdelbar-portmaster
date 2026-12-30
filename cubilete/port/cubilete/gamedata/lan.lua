-- LAN hasta 4 consolas, patrón del Ajedrez/Damas/Cuatro en raya:
-- descubrimiento broadcast UDP + IP manual guardada; partida TCP por
-- líneas con el anfitrión de relé (los invitados hablan con él y él
-- reenvía a todos). Asientos: humanos remotos y, si el anfitrión
-- quiere, IA que mueve el propio anfitrión.
--   HELLO 1
--   LOBBY players=<n> ai=<n> target=<rondas>   (anfitrión -> invitados)
--   START you=<asiento> target=<r> starter=<s> seats=<H/A por asiento>
--   ROLL round=<r> player=<p> n=<1-3> dice=<ddddd> held=<bbbbb>
--   STAND round=<r> player=<p> dice=<ddddd>
--   NEXT player=<p>          (listo para la siguiente ronda/revancha)
--   RESIGN player=<p>
-- Cada lado valida turno, número de tirada y que los dados apartados
-- no cambien entre tiradas antes de aplicar nada.
local M = {}
M.TCP_PORT = 24264
M.UDP_PORT = 24265
M.MAGIC = "CUBILETE1"

function M.encodeAnnounce(ip, port, target, players)
  return string.format("%s ip=%s port=%d target=%d players=%d",
    M.MAGIC, ip, port, target, players)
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
    target = tonumber(kv.target) or 5,
    players = tonumber(kv.players) or 1 }
end

function M.encodeRoll(round, player, n, dice, held)
  return string.format("ROLL round=%d player=%d n=%d dice=%s held=%s",
    round, player, n, dice, held)
end
function M.encodeStand(round, player, dice)
  return string.format("STAND round=%d player=%d dice=%s",
    round, player, dice)
end

function M.decodeLine(line)
  if type(line) ~= "string" then return nil end
  line = line:gsub("\r$", "")
  local r, p, n, dice, held = line:match(
    "^ROLL round=(%d+) player=([1-4]) n=([1-3]) dice=([1-6]+) held=([01]+)$")
  if r and #dice == 5 and #held == 5 then
    return { type = "roll", round = tonumber(r), player = tonumber(p),
      n = tonumber(n), dice = dice, held = held }
  end
  local sr, sp, sdice = line:match(
    "^STAND round=(%d+) player=([1-4]) dice=([1-6]+)$")
  if sr and #sdice == 5 then
    return { type = "stand", round = tonumber(sr), player = tonumber(sp),
      dice = sdice }
  end
  local you, target, starter, seats = line:match(
    "^START you=([1-4]) target=(%d+) starter=([1-4]) seats=([HA]+)$")
  if you and #seats >= 2 and #seats <= 4 then
    return { type = "start", you = tonumber(you),
      target = tonumber(target), starter = tonumber(starter), seats = seats }
  end
  local lp, la, lt = line:match("^LOBBY players=([1-4]) ai=([0-3]) target=(%d+)$")
  if lp then
    return { type = "lobby", players = tonumber(lp), ai = tonumber(la),
      target = tonumber(lt) }
  end
  local np = line:match("^NEXT player=([1-4])$")
  if np then return { type = "next", player = tonumber(np) } end
  local rp = line:match("^RESIGN player=([1-4])$")
  if rp then return { type = "resign", player = tonumber(rp) } end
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
