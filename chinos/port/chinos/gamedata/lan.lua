-- LAN hasta 4 consolas, patrón del resto de Juegos del bar:
-- descubrimiento broadcast UDP + IP manual guardada; partida TCP
-- por líneas con el anfitrión de relé. Manos ocultas de verdad:
-- cada invitado solo manda su puño al anfitrión (HIDE) y nadie ve
-- los demás hasta el REVEAL de fin de mano. Las cantadas sí son
-- públicas, como en la mesa.
--   HELLO 1
--   LOBBY players=<n> ai=<n> mode=<modo>   (anfitrión -> invitados)
--   START you=<asiento> mode=<m> starter=<s> seats=<H/A>
--   HIDE hand=<n> player=<p> coins=<0-3>   (invitado -> anfitrión)
--   HIDDEN hand=<n> player=<p>             (anfitrión -> todos)
--   CALL hand=<n> player=<p> call=<0-12>   (pública, validada)
--   REVEAL hand=<n> hidden=<dddd> calls=<c,c,c,c> winner=<0-4>
--   NEXT player=<p>   listo para la siguiente mano/revancha
--   RESIGN player=<p>
-- El anfitrión valida asiento, mano en curso, rango del puño y
-- que la cantada sea de su turno y no repita número.
local M = {}
M.TCP_PORT = 24284
M.UDP_PORT = 24285
M.MAGIC = "CHINOS1"

function M.encodeAnnounce(ip, port, mode, players)
  return string.format("%s ip=%s port=%d mode=%s players=%d",
    M.MAGIC, ip, port, mode, players)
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
    mode = kv.mode or "manos5", players = tonumber(kv.players) or 1 }
end

function M.decodeLine(line)
  if type(line) ~= "string" then return nil end
  line = line:gsub("\r$", "")
  local h, p, c = line:match("^HIDE hand=(%d+) player=([1-4]) coins=([0-3])$")
  if h then return { type = "hide", hand = tonumber(h),
    player = tonumber(p), coins = tonumber(c) } end
  local hh, hp = line:match("^HIDDEN hand=(%d+) player=([1-4])$")
  if hh then return { type = "hidden", hand = tonumber(hh),
    player = tonumber(hp) } end
  local ch, cp, cc = line:match("^CALL hand=(%d+) player=([1-4]) call=(%d+)$")
  if ch and tonumber(cc) <= 12 then
    return { type = "call", hand = tonumber(ch),
      player = tonumber(cp), call = tonumber(cc) }
  end
  local rh, hidden, calls, winner = line:match(
    "^REVEAL hand=(%d+) hidden=([0-3-]+) calls=([%d,-]+) winner=([0-4])$")
  if rh and #hidden == 4 then
    local callList = {}
    for part in (calls .. ","):gmatch("([^,]*),") do
      callList[#callList + 1] = tonumber(part) or -1
    end
    if #callList == 4 then
      return { type = "reveal", hand = tonumber(rh), hidden = hidden,
        calls = callList, winner = tonumber(winner) }
    end
  end
  local you, mode, starter, seats = line:match(
    "^START you=([1-4]) mode=(%w+) starter=([1-4]) seats=([HA]+)$")
  if you and #seats >= 2 and #seats <= 4 then
    return { type = "start", you = tonumber(you), mode = mode,
      starter = tonumber(starter), seats = seats }
  end
  local lp, la, lm = line:match("^LOBBY players=([1-4]) ai=([0-3]) mode=(%w+)$")
  if lp then
    return { type = "lobby", players = tonumber(lp), ai = tonumber(la),
      mode = lm }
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
