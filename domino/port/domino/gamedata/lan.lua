-- LAN hasta 4 consolas, patrón de la colección de mesa:
-- descubrimiento broadcast UDP + IP manual guardada; partida TCP
-- por líneas con el anfitrión de relé. El anfitrión reparte y
-- conoce todas las manos (valida jugadas y pases); cada invitado
-- solo recibe su mano, nunca las ajenas, hasta la revelación al
-- terminar la mano.
--   HELLO 1
--   LOBBY players=<n> ai=<n> target=<puntos>  (anfitrión -> invitados)
--   START you=<asiento> target=<puntos> seats=<H/A x4>
--   HAND hand=<n> opener=<s> forced=<0/1> scores=<a>,<b> tiles=<...>
--   MOVE hand=<n> player=<s> tile=<ab> end=<L/R/C>
--   PASS hand=<n> player=<s>
--   REVEAL hand=<n> hands=<h1>;<h2>;<h3>;<h4>
--   NEXT player=<s>       (listo para la siguiente mano/revancha)
--   CONVERT player=<s>    (ese asiento pasa a llevarlo la IA)
--   LEAVE player=<s>      (invitado que abandona la mesa)
local M = {}
M.TCP_PORT = 24274
M.UDP_PORT = 24275
M.MAGIC = "DOMINO1"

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
    target = tonumber(kv.target) or 100,
    players = tonumber(kv.players) or 1 }
end

local function validTiles(s)
  if s == "-" then return true end
  if not s or s == "" then return false end
  for part in s:gmatch("[^-]+") do
    if not part:match("^[0-6][0-6]$") then return false end
  end
  return true
end
M.validTiles = validTiles

function M.encodeHand(hand, opener, forced, scoreA, scoreB, tiles)
  return string.format(
    "HAND hand=%d opener=%d forced=%d scores=%d,%d tiles=%s",
    hand, opener, forced and 1 or 0, scoreA, scoreB, tiles)
end
function M.encodeMove(hand, player, tile, side)
  return string.format("MOVE hand=%d player=%d tile=%s end=%s",
    hand, player, tile, side)
end
function M.encodePass(hand, player)
  return string.format("PASS hand=%d player=%d", hand, player)
end
function M.encodeReveal(hand, hands)
  return string.format("REVEAL hand=%d hands=%s", hand,
    table.concat(hands, ";"))
end

function M.decodeLine(line)
  if type(line) ~= "string" then return nil end
  line = line:gsub("\r$", "")
  local h, o, f, sa, sb, tiles = line:match(
    "^HAND hand=(%d+) opener=([1-4]) forced=([01]) scores=(%d+),(%d+) tiles=([0-6-]+)$")
  if h and validTiles(tiles) then
    return { type = "hand", hand = tonumber(h), opener = tonumber(o),
      forced = f == "1", scores = { tonumber(sa), tonumber(sb) },
      tiles = tiles }
  end
  local mh, mp, mt, me = line:match(
    "^MOVE hand=(%d+) player=([1-4]) tile=([0-6][0-6]) end=([LRC])$")
  if mh then
    return { type = "move", hand = tonumber(mh), player = tonumber(mp),
      tile = mt, side = me }
  end
  local ph, pp = line:match("^PASS hand=(%d+) player=([1-4])$")
  if ph then
    return { type = "pass", hand = tonumber(ph), player = tonumber(pp) }
  end
  local rh, rhands = line:match("^REVEAL hand=(%d+) hands=([0-6;%-]+)$")
  if rh then
    local hands = {}
    for part in rhands:gmatch("[^;]+") do hands[#hands + 1] = part end
    if #hands == 4 then
      for _, part in ipairs(hands) do
        if not validTiles(part) then return nil end
      end
      return { type = "reveal", hand = tonumber(rh), hands = hands }
    end
    return nil
  end
  local you, target, seats = line:match(
    "^START you=([1-4]) target=(%d+) seats=([HA]+)$")
  if you and #seats == 4 then
    return { type = "start", you = tonumber(you),
      target = tonumber(target), seats = seats }
  end
  local lp, la, lt = line:match(
    "^LOBBY players=([1-4]) ai=([0-3]) target=(%d+)$")
  if lp then
    return { type = "lobby", players = tonumber(lp), ai = tonumber(la),
      target = tonumber(lt) }
  end
  local np = line:match("^NEXT player=([1-4])$")
  if np then return { type = "next", player = tonumber(np) } end
  local cp = line:match("^CONVERT player=([1-4])$")
  if cp then return { type = "convert", player = tonumber(cp) } end
  local xp = line:match("^LEAVE player=([1-4])$")
  if xp then return { type = "leave", player = tonumber(xp) } end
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
