#!/bin/bash
# Cuatro en raya para PortMaster — Smok v1
# Runtime love_11.5 incluido en PortMaster; no se empaqueta el motor.
XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}
if [ -d "/opt/system/Tools/PortMaster/" ]; then controlfolder="/opt/system/Tools/PortMaster"
elif [ -d "/opt/tools/PortMaster/" ]; then controlfolder="/opt/tools/PortMaster"
elif [ -d "$XDG_DATA_HOME/PortMaster/" ]; then controlfolder="$XDG_DATA_HOME/PortMaster"
else controlfolder="/roms/ports/PortMaster"; fi
source "$controlfolder/control.txt"
[ -f "${controlfolder}/mod_${CFW_NAME}.txt" ] && source "${controlfolder}/mod_${CFW_NAME}.txt"
get_controls
SCRIPTDIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd)"
GAMEDIR=""
for d in "/${directory#/}/ports/cuatroenraya" "$SCRIPTDIR/cuatroenraya" "$SCRIPTDIR" /userdata/roms/ports/cuatroenraya /roms/ports/cuatroenraya /storage/roms/ports/cuatroenraya; do
  [ -f "$d/gamedata/main.lua" ] && { GAMEDIR="$d"; break; }
  [ -f "$d/cuatroenraya/gamedata/main.lua" ] && { GAMEDIR="$d/cuatroenraya"; break; }
done
[ -n "$GAMEDIR" ] || { echo "ERROR: cuatroenraya/gamedata/main.lua not found"; exit 1; }
CONFDIR="$GAMEDIR/conf"; mkdir -p "$CONFDIR"; cd "$GAMEDIR" || exit 1
> "$GAMEDIR/log.txt" && exec > >(tee "$GAMEDIR/log.txt") 2>&1
echo "=== Cuatro en raya PortMaster (Smok) v1 ==="; echo "GAMEDIR=$GAMEDIR CFW=${CFW_NAME:-?} arch=${DEVICE_ARCH:-?}"
export XDG_DATA_HOME="$CONFDIR" SDL_GAMECONTROLLERCONFIG="$sdl_controllerconfig"
source "$controlfolder/runtimes/love_11.5/love.txt"
$GPTOKEYB "$LOVE_GPTK" &
pm_platform_helper "$LOVE_BINARY"
$LOVE_RUN "$GAMEDIR/gamedata"; CODE=$?
echo "Cuatro en raya exited with code $CODE"; pm_finish; exit $CODE
