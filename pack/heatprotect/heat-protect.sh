#!/bin/bash
# heat-protect.sh — pausa y reanuda la carga según la temperatura de la batería.
# Licencia MIT. DayByDay Consulting, 2026.
# Lee la temperatura de la batería y pausa / reanuda la carga.
#
#   heat-protect.sh            -> aplica la lógica
#   heat-protect.sh --status   -> muestra estado
#
# Configuración en ~/.config/heatprotect.conf

CONF="$HOME/.config/heatprotect.conf"
ENABLED=1; NOTIFY=1; MAX_TEMP=35; RESUME_TEMP=33; CHARGE_LIMIT=60
[ -f "$CONF" ] && . "$CONF"

LOG="$HOME/Library/Logs/heatprotect.log"
STATE_FILE="$HOME/.config/heatprotect.state"
DOMAINS=("com.apphousekitchen.aldente-pro" "com.apphousekitchen.aldente")

bat() { /usr/sbin/ioreg -rn AppleSmartBattery -w0; }

read_battery() {
  local out; out=$(bat)
  RAW_TEMP=$(awk -F'= ' '/"Temperature" =/{print $2; exit}' <<<"$out" | tr -dc '0-9')
  SOC=$(grep -oE '"UISoc"=[0-9]+' <<<"$out" | head -1 | cut -d= -f2)
  CHARGING_MA=$(awk -F'= ' '/"ChargerData" =/{print $2; exit}' <<<"$out" | grep -oE '"ChargingCurrent"=[0-9]+' | cut -d= -f2)
  if [ "${CHARGING_MA:-0}" -gt 50 ]; then CHARGING="Yes"; else CHARGING="No"; fi
  PLUGGED=$(awk -F'= ' '/"ExternalConnected" =/{print $2; exit}' <<<"$out" | tr -d ' ')
  TEMP=$(awk -v r="${RAW_TEMP:-0}" 'BEGIN{printf "%.2f", r/100}')
}

log() { printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG"; }

notify() {
  [ "$NOTIFY" = "1" ] || return 0
  /usr/bin/osascript -e "display notification \"$1\" with title \"Protección térmica\"" >/dev/null 2>&1
}

apply_chargeval() {
  /usr/bin/killall AlDente 2>/dev/null
  sleep 1.2
  for d in "${DOMAINS[@]}"; do
    /usr/bin/defaults write "$d" allowChargeLimitsBelow80 -bool true
    /usr/bin/defaults write "$d" chargeVal -int "$1"
  done
  /usr/bin/open -g -a AlDente
}

pause_charging() {
  /usr/bin/open -g "aldente://pause"
  sleep 5
  read_battery
  if [ "$PLUGGED" = "Yes" ] && [ "$CHARGING" = "Yes" ]; then
    # el comando URL no ha surtido efecto: forzamos por chargeVal + reinicio
    apply_chargeval 5
    log "  (forzado por chargeVal=5 + reinicio de AlDente)"
  fi
}

resume_charging() {
  /usr/bin/open -g "aldente://topup"
  sleep 5
  read_battery
  local cur=""; for d in "${DOMAINS[@]}"; do cur=$(/usr/bin/defaults read "$d" chargeVal 2>/dev/null | tr -dc '0-9'); [ -n "$cur" ] && break; done
  if [ "$PLUGGED" = "Yes" ] && [ "$cur" != "${CHARGE_LIMIT}" ]; then
    apply_chargeval "$CHARGE_LIMIT"
    log "  (restaurado chargeVal=$CHARGE_LIMIT + reinicio de AlDente)"
  fi
}

MODE="run"
case "$1" in
  --status) MODE="status" ;;
esac

read_battery
[ -z "$RAW_TEMP" ] && exit 0
STATE=$(cat "$STATE_FILE" 2>/dev/null || echo normal)

if [ "$MODE" = "status" ]; then
  echo "temperatura: ${TEMP} °C | batería: ${SOC} % | cargando: ${CHARGING} | enchufado: ${PLUGGED} | estado: ${STATE} | protección: ${ENABLED} | límite: ${MAX_TEMP} °C (reanuda ${RESUME_TEMP} °C) | límite carga: ${CHARGE_LIMIT} %"
  exit 0
fi

# Protección desactivada: si estábamos enfriando, devolvemos la carga a la normalidad
if [ "$ENABLED" != "1" ]; then
  if [ "$STATE" = "cooling" ]; then
    resume_charging
    echo normal > "$STATE_FILE"
    log "PROTECCIÓN DESACTIVADA -> restauro límite de carga ${CHARGE_LIMIT} %"
  fi
  exit 0
fi

HOT=$(awk -v t="$TEMP" -v m="$MAX_TEMP" 'BEGIN{print (t>=m)?1:0}')
COOL=$(awk -v t="$TEMP" -v r="$RESUME_TEMP" 'BEGIN{print (t<=r)?1:0}')

if [ "$HOT" = "1" ] && [ "$STATE" != "cooling" ]; then
  pause_charging
  echo cooling > "$STATE_FILE"
  log "CALOR ${TEMP}°C >= ${MAX_TEMP}°C -> pauso carga"
  notify "Batería a ${TEMP}°C: pauso la carga"
elif [ "$COOL" = "1" ] && [ "$STATE" = "cooling" ]; then
  resume_charging
  echo normal > "$STATE_FILE"
  log "FRÍO ${TEMP}°C <= ${RESUME_TEMP}°C -> reanudo carga (límite ${CHARGE_LIMIT} %)"
  notify "Batería a ${TEMP}°C: reanudo la carga"
fi
