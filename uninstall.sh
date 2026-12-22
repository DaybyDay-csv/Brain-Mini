#!/bin/bash
# Desinstala Brain Mini (deja las apps de terceros instaladas para no borrar datos ajenos).
set -euo pipefail

YES=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --yes|-y) YES=1; shift ;;
    *) echo "Opción desconocida: $1" >&2; exit 2 ;;
  esac
done

if [ "$YES" = 0 ]; then
  printf '¿Desinstalar Brain Mini (app, runtime, LaunchAgents, CLI y HeatProtect)? [s/N] '
  read -r answer
  case "$answer" in s|S|si|sí|y|Y) ;; *) echo "Cancelado"; exit 0 ;; esac
fi

AGENTS="$HOME/Library/LaunchAgents"
for label in com.daybyday.brain-mini com.daybyday.brain-mini-worker com.daybyday.heatprotect.monitor com.daybyday.heatprotectbar; do
  launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
  rm -f "$AGENTS/$label.plist"
done

pkill -f "Brain Mini.app/Contents/MacOS/BrainMini" 2>/dev/null || true
pkill -f "worker_service.py" 2>/dev/null || true
pkill -f "HeatProtectBar.app/Contents/MacOS/HeatProtectBar" 2>/dev/null || true

rm -rf "$HOME/Applications/Brain Mini.app" "$HOME/Applications/HeatProtectBar.app" \
       "$HOME/Library/Application Support/BrainMini" \
       "$HOME/Library/Logs/BrainMini" \
       "$HOME/bin/brain-mini"
if [ -L /usr/local/bin/brain-mini ]; then
  if [ -w /usr/local/bin ]; then rm -f /usr/local/bin/brain-mini; else sudo rm -f /usr/local/bin/brain-mini; fi
fi

echo "Brain Mini desinstalado. Magnitude, Macs Fan Control, AlDente, Turbo Boost Switcher y HeatProtect (~/bin/heat-protect.sh, ~/.config/heatprotect.conf) no se borran automáticamente."
