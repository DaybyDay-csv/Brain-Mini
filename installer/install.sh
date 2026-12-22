#!/bin/bash
# Brain Mini · instalador todo-en-uno para macOS (Magnitude + control térmico/batería/Turbo + widget)
set -euo pipefail

SOURCE_DIR=""
DRY_RUN=0
SKIP_DEPS=0
SKIP_MODEL=0
NO_LAUNCH=0
NO_AGENTS=0
FORCE_APP=0
MODELS_DIR_OVERRIDE=""

while [ "$#" -gt 0 ]; do
  case "$1" in
    --source) SOURCE_DIR="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --skip-deps) SKIP_DEPS=1; shift ;;
    --skip-model) SKIP_MODEL=1; shift ;;
    --no-launch) NO_LAUNCH=1; shift ;;
    --no-agents) NO_AGENTS=1; shift ;;
    --force-app) FORCE_APP=1; shift ;;
    --models-dir) MODELS_DIR_OVERRIDE="$2"; shift 2 ;;
    -h|--help)
      cat <<'USAGE'
Uso: bash install.sh [opciones]
  --dry-run        Muestra las acciones sin ejecutarlas
  --skip-deps      No instala apps de terceros (Magnitude, Fan Control, AlDente, Turbo)
  --skip-model     No descarga el modelo Qwen 3.5 4B
  --no-launch      No abre apps ni el asistente de permisos al terminar
  --no-agents      No crea/carga LaunchAgents ni enlaces en /usr/local/bin (pruebas)
  --force-app      Reinstala Brain Mini.app aunque exista
  --models-dir R   Directorio de modelos de Magnitude (solo si hay que configurarlo)
USAGE
      exit 0 ;;
    *) echo "Opción desconocida: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$SOURCE_DIR" ]; then
  SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fi
PACK="$SOURCE_DIR/pack"
[ -d "$PACK/runtime" ] || { echo "No encuentro pack/runtime en $SOURCE_DIR" >&2; exit 1; }

BLUE=''; GREEN=''; YELLOW=''; RED=''; RESET=''
if [ -t 1 ]; then BLUE=$'\033[1;34m'; GREEN=$'\033[1;32m'; YELLOW=$'\033[1;33m'; RED=$'\033[1;31m'; RESET=$'\033[0m'; fi
step() { printf '%s▸ %s%s\n' "$BLUE" "$*" "$RESET"; }
ok() { printf '%s✓ %s%s\n' "$GREEN" "$*" "$RESET"; }
warn() { printf '%s⚠ %s%s\n' "$YELLOW" "$*" "$RESET"; }
fail() { printf '%s✗ %s%s\n' "$RED" "$*" "$RESET" >&2; exit 1; }

APP_SUPPORT="$HOME/Library/Application Support/BrainMini"
RUNTIME="$APP_SUPPORT/runtime"
APP_DIR="$HOME/Applications/Brain Mini.app"
HEAT_APP="$HOME/Applications/HeatProtectBar.app"
LOG_DIR="$HOME/Library/Logs/BrainMini"
AGENTS_DIR="$HOME/Library/LaunchAgents"
BIN_DIR="$HOME/bin"
CLI_PATH="$BIN_DIR/brain-mini"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/brain-mini-install.XXXXXX")"
SUDO_KEEPALIVE=""
SUDO_ACTIVE=0
BRAIN_APP_INSTALLED_BY_PACK=0

cleanup() {
  if [ -n "${SUDO_KEEPALIVE:-}" ]; then kill "$SUDO_KEEPALIVE" 2>/dev/null || true; fi
  rm -rf "$TMP"
}
trap cleanup EXIT

run() {
  if [ "$DRY_RUN" = 1 ]; then printf '  [dry-run] %s\n' "$*"; return 0; fi
  "$@"
}
run_sudo() {
  if [ "$DRY_RUN" = 1 ]; then printf '  [dry-run] sudo %s\n' "$*"; return 0; fi
  sudo "$@"
}

start_sudo() {
  if [ "$DRY_RUN" = 1 ]; then return 0; fi
  if sudo -n true 2>/dev/null; then SUDO_ACTIVE=1; return 0; fi
  printf '%sSe necesita tu contraseña de administrador una vez para instalar apps y helpers del sistema.%s\n' "$BLUE" "$RESET"
  if ! sudo -v; then fail "No se pudo obtener permiso de administrador"; fi
  SUDO_ACTIVE=1
  ( while sleep 50; do kill -0 $$ 2>/dev/null || exit 0; sudo -n true 2>/dev/null || exit 0; done ) >/dev/null 2>&1 &
  SUDO_KEEPALIVE=$!
}

download() {
  local url="$1" out="$2"
  if [ "$DRY_RUN" = 1 ]; then echo "  [dry-run] curl -fsSL $url -o $out"; : > "$out"; return 0; fi
  curl -fsSL --retry 3 --connect-timeout 20 "$url" -o "$out"
}

sha256_file() { shasum -a 256 "$1" | awk '{print $1}'; }

verify_sha() {
  local file="$1" expected="$2" name="$3"
  if [ "$DRY_RUN" = 1 ]; then return 0; fi
  local actual
  actual="$(sha256_file "$file")"
  [ "$actual" = "$expected" ] || fail "Checksum incorrecto para $name ($actual != $expected)"
}

find_app() {
  local bundle_id="$1" app_name="$2" candidate
  for candidate in "/Applications/$app_name" "$HOME/Applications/$app_name"; do
    if [ -d "$candidate" ]; then printf '%s\n' "$candidate"; return 0; fi
  done
  if command -v mdfind >/dev/null 2>&1; then
    candidate="$(mdfind "kMDItemCFBundleIdentifier == '$bundle_id'" 2>/dev/null | head -1 || true)"
    if [ -n "$candidate" ] && [ -d "$candidate" ]; then printf '%s\n' "$candidate"; return 0; fi
  fi
  return 1
}

install_app_dir() {
  local src="$1" name="$2"
  if [ -w /Applications ]; then
    run rm -rf "/Applications/$name"
    run ditto "$src" "/Applications/$name"
    run xattr -cr "/Applications/$name" || true
  else
    run_sudo rm -rf "/Applications/$name"
    run_sudo ditto "$src" "/Applications/$name"
    run_sudo xattr -cr "/Applications/$name" || true
  fi
}

copy_plist_agent() {
  local label="$1" content="$2"
  local dest="$AGENTS_DIR/$label.plist"
  if [ "$DRY_RUN" = 1 ]; then echo "  [dry-run] escribir $dest"; return 0; fi
  mkdir -p "$AGENTS_DIR"
  printf '%s' "$content" > "$dest"
  chmod 644 "$dest"
}

bootstrap_agent() {
  local label="$1"
  if [ "$DRY_RUN" = 1 ] || [ "$NO_AGENTS" = 1 ]; then return 0; fi
  local plist="$AGENTS_DIR/$label.plist"
  [ -f "$plist" ] || return 0
  launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$plist" 2>/dev/null || warn "No se pudo cargar $label (se cargará al iniciar sesión)"
}

ensure_python() {
  local candidate=""
  for candidate in /usr/local/bin/python3 /opt/homebrew/bin/python3; do
    if [ -x "$candidate" ] && "$candidate" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)' >/dev/null 2>&1; then
      PYTHON="$candidate"
      ok "Python $("$PYTHON" -c 'import sys;print(".".join(map(str,sys.version_info[:3])))') en $PYTHON"
      return 0
    fi
  done
  candidate="$(command -v python3 2>/dev/null || true)"
  if [ -n "$candidate" ] && { [ "$candidate" != "/usr/bin/python3" ] || xcode-select -p >/dev/null 2>&1; } && "$candidate" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)' >/dev/null 2>&1; then
    PYTHON="$candidate"
    ok "Python $("$PYTHON" -c 'import sys;print(".".join(map(str,sys.version_info[:3])))') en $PYTHON"
    return 0
  fi
  step "Python 3 no disponible; instalando Python 3.12 oficial (universal2)…"
  local pkg="$TMP/python-3.12.8.pkg"
  download "https://www.python.org/ftp/python/3.12.8/python-3.12.8-macos11.pkg" "$pkg"
  run_sudo /usr/sbin/installer -pkg "$pkg" -target /
  PYTHON="$(command -v python3 || true)"
  [ -n "$PYTHON" ] || PYTHON="/usr/local/bin/python3"
  if [ "$DRY_RUN" = 0 ] && ! "$PYTHON" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)' >/dev/null 2>&1; then
    fail "Python no quedó disponible; instálalo manualmente desde python.org y reintenta"
  fi
  ok "Python instalado en $PYTHON"
}

install_magnitude() {
  step "Magnitude (IA local)"
  local app
  app="$(find_app dev.magnitude.desktop "Magnitude.app" || true)"
  if [ -n "$app" ]; then
    ok "Magnitude ya instalado en $app; no se duplica"
  else
    if [ "$DRY_RUN" = 1 ]; then
      echo "  [dry-run] instalador oficial: curl -fsSL https://magnitude.dev/install.sh | sh -s -- --desktop"
      app="/Applications/Magnitude.app"
    else
      curl -fsSL https://magnitude.dev/install.sh | sh -s -- --desktop || fail "Falló el instalador oficial de Magnitude"
      app="$(find_app dev.magnitude.desktop "Magnitude.app" || echo /Applications/Magnitude.app)"
      ok "Magnitude instalado en $app"
    fi
  fi
  MAG_APP="$app"
  if [ -n "${MAG_APP:-}" ] && [ -x "$MAG_APP/Contents/Resources/magnitude" ]; then
    run mkdir -p "$HOME/.magnitude/bin"
    run ln -sf "$MAG_APP/Contents/Resources/magnitude" "$HOME/.magnitude/bin/magnitude"
  fi
  if [ "$DRY_RUN" = 0 ]; then open -g -a "$MAG_APP" 2>/dev/null || true; fi
}

install_macs_fan() {
  step "Macs Fan Control"
  local app
  app="$(find_app com.crystalidea.macsfancontrol "Macs Fan Control.app" || true)"
  if [ -n "$app" ]; then
    ok "Macs Fan Control ya instalado en $app; no se duplica"
  else
    local url="https://github.com/crystalidea/macs-fan-control/releases/download/v1.5.23/macsfancontrol.zip"
    local sha="b8ae0349408cfb1036861467dcfa2897b2357d7b69ae7558b725101ac0b87f8c"
    local zip="$TMP/macsfancontrol.zip"
    download "$url" "$zip"
    verify_sha "$zip" "$sha" "Macs Fan Control"
    if [ "$DRY_RUN" = 0 ]; then
      mkdir -p "$TMP/mfc"
      ditto -x -k "$zip" "$TMP/mfc"
      local src
      src="$(find "$TMP/mfc" -maxdepth 3 -name "Macs Fan Control.app" | head -1)"
      [ -n "$src" ] || fail "No se encontró Macs Fan Control.app en el zip"
      install_app_dir "$src" "Macs Fan Control.app"
      app="/Applications/Macs Fan Control.app"
      ok "Macs Fan Control instalado"
    else
      app="/Applications/Macs Fan Control.app"
    fi
  fi
  MFC_APP="$app"
  install_helper_from_app "$app" "com.crystalidea.macsfancontrol.smcwrite" "Contents/Library/LaunchServices/com.crystalidea.macsfancontrol.smcwrite" "true"
  if [ "$DRY_RUN" = 0 ]; then open -g -a "$MFC_APP" 2>/dev/null || true; fi
}

install_aldente() {
  step "AlDente"
  local app new_install=0
  app="$(find_app com.apphousekitchen.aldente-pro "AlDente.app" || true)"
  if [ -n "$app" ]; then
    ok "AlDente ya instalado en $app; no se duplica"
  else
    new_install=1
    local url="https://apphousekitchen.com/aldente/AlDente1.40.3.dmg"
    local sha="47ef3b30415a049173ca564ec4d34bcedf22806934e613d1f9bf0723c88d7cdb"
    local dmg="$TMP/aldente.dmg"
    download "$url" "$dmg"
    verify_sha "$dmg" "$sha" "AlDente"
    if [ "$DRY_RUN" = 0 ]; then
      local mnt="$TMP/aldente-mnt"; mkdir -p "$mnt"
      hdiutil attach -nobrowse -readonly -mountpoint "$mnt" "$dmg" >/dev/null
      [ -d "$mnt/AlDente.app" ] || { hdiutil detach "$mnt" >/dev/null 2>&1 || true; fail "No se encontró AlDente.app en el DMG"; }
      install_app_dir "$mnt/AlDente.app" "AlDente.app"
      hdiutil detach "$mnt" >/dev/null 2>&1 || true
      app="/Applications/AlDente.app"
      ok "AlDente instalado"
    else
      app="/Applications/AlDente.app"
    fi
  fi
  AL_APP="$app"
  install_helper_from_app "$app" "com.apphousekitchen.aldente-pro.helper" "Contents/Library/LaunchServices/com.apphousekitchen.aldente-pro.helper" "false"
  if [ "$new_install" = 1 ] && [ "$DRY_RUN" = 0 ]; then
    for domain in com.apphousekitchen.aldente-pro com.apphousekitchen.aldente; do
      defaults write "$domain" allowChargeLimitsBelow80 -bool true
      defaults write "$domain" chargeVal -int 70
    done
  fi
  if [ "$DRY_RUN" = 0 ]; then open -g -a "$AL_APP" 2>/dev/null || true; fi
}

install_turbo_boost() {
  step "Turbo Boost Switcher"
  if [ "$(uname -m)" != "x86_64" ]; then
    ok "Apple Silicon: Turbo Boost no aplica; se omite Turbo Boost Switcher"
    TURBO_APP=""
    return 0
  fi
  local app
  app="$(find_app rugarciap.com.Turbo-Boost-Switcher "Turbo Boost Switcher.app" || true)"
  if [ -n "$app" ]; then
    ok "Turbo Boost Switcher ya instalado en $app; no se duplica"
  else
    local url="https://turbo-boost-switcher.s3.amazonaws.com/Turbo_Boost_Switcher_v2.13.0.dmg"
    local sha="0f0e0e5edd8ceec49b9b744cdce72578775e2124e1c5f930c49e05ee522d98f9"
    local dmg="$TMP/turbo.dmg"
    download "$url" "$dmg"
    verify_sha "$dmg" "$sha" "Turbo Boost Switcher"
    if [ "$DRY_RUN" = 0 ]; then
      local mnt="$TMP/turbo-mnt"; mkdir -p "$mnt"
      hdiutil attach -nobrowse -readonly -mountpoint "$mnt" "$dmg" >/dev/null
      [ -d "$mnt/Turbo Boost Switcher.app" ] || { hdiutil detach "$mnt" >/dev/null 2>&1 || true; fail "No se encontró Turbo Boost Switcher.app en el DMG"; }
      install_app_dir "$mnt/Turbo Boost Switcher.app" "Turbo Boost Switcher.app"
      if [ -d "$mnt/tbswitcher_resources" ]; then
        if [ -w /Applications ]; then run rm -rf "/Applications/tbswitcher_resources"; run ditto "$mnt/tbswitcher_resources" "/Applications/tbswitcher_resources";
        else run_sudo rm -rf "/Applications/tbswitcher_resources"; run_sudo ditto "$mnt/tbswitcher_resources" "/Applications/tbswitcher_resources"; fi
      fi
      hdiutil detach "$mnt" >/dev/null 2>&1 || true
      app="/Applications/Turbo Boost Switcher.app"
      ok "Turbo Boost Switcher instalado"
    else
      app="/Applications/Turbo Boost Switcher.app"
    fi
  fi
  TURBO_APP="$app"
  if [ "$DRY_RUN" = 0 ]; then open -g -a "$TURBO_APP" 2>/dev/null || true; fi
}

install_helper_from_app() {
  local app="$1" label="$2" rel="$3" run_at_load="$4"
  if [ -z "$app" ] || [ ! -d "$app" ]; then return 0; fi
  local src="$app/$rel"
  if [ ! -f "$src" ]; then
    warn "No se encontró el helper $label dentro de $app; la app lo instalará al abrirse"
    return 0
  fi
  if [ -f "/Library/PrivilegedHelperTools/$label" ] && [ -f "/Library/LaunchDaemons/$label.plist" ]; then
    return 0
  fi
  step "Instalando helper $label"
  local plist="$TMP/$label.plist"
  cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>MachServices</key><dict><key>$label</key><true/></dict>
  <key>Program</key><string>/Library/PrivilegedHelperTools/$label</string>
  <key>ProgramArguments</key><array><string>/Library/PrivilegedHelperTools/$label</string></array>
$(if [ "$run_at_load" = "true" ]; then printf '  <key>RunAtLoad</key><true/>\n'; fi)</dict>
</plist>
EOF
  run_sudo mkdir -p /Library/PrivilegedHelperTools
  run_sudo cp "$src" "/Library/PrivilegedHelperTools/$label"
  run_sudo chown root:wheel "/Library/PrivilegedHelperTools/$label"
  run_sudo chmod 755 "/Library/PrivilegedHelperTools/$label"
  run_sudo cp "$plist" "/Library/LaunchDaemons/$label.plist"
  run_sudo chown root:wheel "/Library/LaunchDaemons/$label.plist"
  run_sudo chmod 644 "/Library/LaunchDaemons/$label.plist"
  if [ "$DRY_RUN" = 0 ]; then
    sudo launchctl bootout "system/$label" 2>/dev/null || true
    sudo launchctl bootstrap system "/Library/LaunchDaemons/$label.plist" 2>/dev/null || warn "No se pudo cargar el helper $label; ábrelo desde su app si lo pide"
  fi
}

install_heatprotect() {
  step "HeatProtect (batería)"
  run mkdir -p "$BIN_DIR" "$HOME/.config" "$LOG_DIR"
  run cp "$PACK/heatprotect/heat-protect.sh" "$BIN_DIR/heat-protect.sh"
  run chmod 755 "$BIN_DIR/heat-protect.sh"
  if [ ! -f "$HOME/.config/heatprotect.conf" ]; then
    if [ "$DRY_RUN" = 1 ]; then echo "  [dry-run] crear ~/.config/heatprotect.conf"; else
      cat > "$HOME/.config/heatprotect.conf" <<'CONF'
# Protección térmica AlDente (editable también desde la barra de menús)
ENABLED=1
NOTIFY=1
MAX_TEMP=35
RESUME_TEMP=33
CHARGE_LIMIT=70
CONF
    fi
  fi
  if [ ! -d "$HEAT_APP" ]; then
    if [ "$DRY_RUN" = 1 ]; then echo "  [dry-run] instalar HeatProtectBar.app"; else
      mkdir -p "$HEAT_APP/Contents/MacOS"
      cp "$PACK/heatprotect/HeatProtectBar-universal" "$HEAT_APP/Contents/MacOS/HeatProtectBar"
      chmod 755 "$HEAT_APP/Contents/MacOS/HeatProtectBar"
      cat > "$HEAT_APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>HeatProtectBar</string>
<key>CFBundleIdentifier</key><string>com.daybyday.heatprotectbar</string>
<key>CFBundleExecutable</key><string>HeatProtectBar</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
      xattr -cr "$HEAT_APP" || true
      codesign --force --sign - "$HEAT_APP" >/dev/null 2>&1 || true
    fi
  fi
  copy_plist_agent "com.daybyday.heatprotect.monitor" "<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">
<plist version=\"1.0\"><dict>
<key>Label</key><string>com.daybyday.heatprotect.monitor</string>
<key>ProgramArguments</key><array><string>/bin/bash</string><string>$BIN_DIR/heat-protect.sh</string></array>
<key>RunAtLoad</key><true/>
<key>StartInterval</key><integer>60</integer>
<key>StandardErrorPath</key><string>$LOG_DIR/heatprotect.monitor.err.log</string>
</dict></plist>"
  copy_plist_agent "com.daybyday.heatprotectbar" "<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">
<plist version=\"1.0\"><dict>
<key>Label</key><string>com.daybyday.heatprotectbar</string>
<key>ProgramArguments</key><array><string>$HEAT_APP/Contents/MacOS/HeatProtectBar</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><true/>
<key>LimitLoadToSessionType</key><string>Aqua</string>
<key>StandardErrorPath</key><string>$LOG_DIR/heatprotectbar.err.log</string>
</dict></plist>"
  bootstrap_agent "com.daybyday.heatprotect.monitor"
  bootstrap_agent "com.daybyday.heatprotectbar"
}

install_runtime() {
  step "Runtime local de Brain Mini"
  run mkdir -p "$APP_SUPPORT" "$RUNTIME" "$LOG_DIR" "$BIN_DIR"
  if [ "$DRY_RUN" = 1 ]; then
    echo "  [dry-run] copiar runtime a $RUNTIME"
  else
    for f in "$PACK"/runtime/*; do
      base="$(basename "$f")"
      case "$base" in
        config.json|local_ai_mode.json|memory_policy.json|state|__pycache__) continue ;;
      esac
      cp "$f" "$RUNTIME/$base"
    done
    chmod 755 "$RUNTIME"/*.py "$RUNTIME"/brain-mini 2>/dev/null || true
  fi
  # config base
  if [ ! -f "$APP_SUPPORT/config.json" ]; then
    if [ "$DRY_RUN" = 1 ]; then echo "  [dry-run] crear config.json"; else
      printf '{\n  "endpoint": "http://127.0.0.1:10100/inference/v1",\n  "model_id": "",\n  "profile": "auto",\n  "installed_by": "Brain-Mini pack"\n}\n' > "$APP_SUPPORT/config.json"
    fi
  fi
  # local_ai_mode.json: turbo supported only on Intel
  if [ "$DRY_RUN" = 0 ]; then
    local fresh_mode=0 fresh_policy=0
    if [ ! -f "$RUNTIME/local_ai_mode.json" ]; then
      cp "$PACK/runtime/local_ai_mode.json" "$RUNTIME/local_ai_mode.json"; fresh_mode=1
    fi
    "$PYTHON" - "$RUNTIME/local_ai_mode.json" "$(uname -m)" <<'PY'
import json, sys
path, arch = sys.argv[1], sys.argv[2]
data = json.load(open(path))
data["turbo_boost_supported"] = (arch == "x86_64")
json.dump(data, open(path, "w"), indent=2, ensure_ascii=False)
open(path, "a").write("\n")
PY
    if [ ! -f "$RUNTIME/memory_policy.json" ]; then
      cp "$PACK/runtime/memory_policy.json" "$RUNTIME/memory_policy.json"; fresh_policy=1
    fi
    if [ "$fresh_policy" = 1 ]; then
      mem_bytes="$(sysctl -n hw.memsize 2>/dev/null || echo 0)"
      "$PYTHON" - "$RUNTIME/memory_policy.json" "$mem_bytes" <<'PY'
import json, sys
path, mem = sys.argv[1], int(sys.argv[2])
gib = mem / (1024 ** 3) if mem else 0
data = json.load(open(path))
small = 15
if 0 < gib < 24:
    small = max(9, round(gib * 0.6, 1))
for name, profile in (data.get("profiles") or {}).items():
    profile["min_headroom_gib"]["small"] = small
    if name == "normal":
        profile["min_headroom_gib"]["main"] = None
json.dump(data, open(path, "w"), indent=2, ensure_ascii=False)
open(path, "a").write("\n")
PY
    fi
  fi
  # CLI + desinstalador local
  run cp "$PACK/bin/brain-mini" "$CLI_PATH"
  run cp "$SOURCE_DIR/uninstall.sh" "$APP_SUPPORT/uninstall.sh"
  run chmod 755 "$APP_SUPPORT/uninstall.sh"
  run chmod 755 "$CLI_PATH"
  if [ "$NO_AGENTS" = 0 ] && [ "$DRY_RUN" = 0 ]; then
    if [ -w /usr/local/bin ] || [ "$SUDO_ACTIVE" = 1 ]; then
      if [ -w /usr/local/bin ]; then ln -sf "$CLI_PATH" /usr/local/bin/brain-mini 2>/dev/null || true
      else sudo ln -sf "$CLI_PATH" /usr/local/bin/brain-mini 2>/dev/null || true; fi
    fi
  fi
}

install_brain_mini_app() {
  step "Aplicación Brain Mini (widget de barra de menús)"
  local existing="" 
  existing="$(find_app com.daybyday.brain-mini "Brain Mini.app" || true)"
  if [ -n "$existing" ] && [ "$FORCE_APP" = 0 ]; then
    ok "Brain Mini ya instalado en $existing; no se duplica"
    BRAIN_APP="$existing"
    return 0
  fi
  BRAIN_APP="$APP_DIR"
  if [ "$DRY_RUN" = 1 ]; then
    echo "  [dry-run] crear $APP_DIR con binario universal y Info.plist"
    return 0
  fi
  rm -rf "$APP_DIR"
  mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
  cp "$PACK/mac-menu/BrainMini-universal" "$APP_DIR/Contents/MacOS/BrainMini"
  chmod 755 "$APP_DIR/Contents/MacOS/BrainMini"
  for asset in AppIcon.icns Logo.png Logo@2x.png LogoMenuTemplate.png LogoMenuTemplate@2x.png; do
    if [ -f "$PACK/mac-menu/assets/$asset" ]; then cp "$PACK/mac-menu/assets/$asset" "$APP_DIR/Contents/Resources/$asset"; fi
  done
  local safe_runtime="${RUNTIME//&/&amp;}"
  local safe_python="${PYTHON//&/&amp;}"
  cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.daybyday.brain-mini</string>
<key>CFBundleName</key><string>Brain Mini</string>
<key>CFBundleDisplayName</key><string>Brain Mini</string>
<key>CFBundleExecutable</key><string>BrainMini</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>2</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSAppleEventsUsageDescription</key><string>Brain Mini usa System Events para activar o desactivar Turbo Boost y ajustar el modo diario.</string>
<key>BrainRuntime</key><string>$safe_runtime</string>
<key>BrainPython</key><string>$safe_python</string>
</dict></plist>
PLIST
  xattr -cr "$APP_DIR" || true
  codesign --force --sign - "$APP_DIR" >/dev/null 2>&1 || true
  BRAIN_APP_INSTALLED_BY_PACK=1
  ok "Brain Mini instalado en $APP_DIR"
}

install_agents() {
  if [ "$NO_AGENTS" = 1 ]; then
    ok "LaunchAgents omitidos (--no-agents)"
    return 0
  fi
  step "Servicios de inicio (LaunchAgents)"
  local worker_plist="com.daybyday.brain-mini-worker"
  copy_plist_agent "$worker_plist" "<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">
<plist version=\"1.0\"><dict>
<key>Label</key><string>$worker_plist</string>
<key>ProgramArguments</key><array><string>$PYTHON</string><string>$RUNTIME/worker_service.py</string></array>
<key>WorkingDirectory</key><string>$RUNTIME</string>
<key>EnvironmentVariables</key><dict>
<key>HOME</key><string>$HOME</string>
<key>PATH</key><string>/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
<key>BRAIN_MINI_HOME</key><string>$APP_SUPPORT</string>
<key>PYTHONUNBUFFERED</key><string>1</string>
</dict>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><true/>
<key>ProcessType</key><string>Background</string>
<key>ThrottleInterval</key><integer>10</integer>
<key>StandardOutPath</key><string>$LOG_DIR/worker.out.log</string>
<key>StandardErrorPath</key><string>$LOG_DIR/worker.err.log</string>
</dict></plist>"
  bootstrap_agent "$worker_plist"

  if [ "$BRAIN_APP_INSTALLED_BY_PACK" = 1 ] && [ -n "${BRAIN_APP:-}" ] && [ -x "$BRAIN_APP/Contents/MacOS/BrainMini" ]; then
    local app_plist="com.daybyday.brain-mini"
    copy_plist_agent "$app_plist" "<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">
<plist version=\"1.0\"><dict>
<key>Label</key><string>$app_plist</string>
<key>ProgramArguments</key><array><string>$BRAIN_APP/Contents/MacOS/BrainMini</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><true/>
<key>LimitLoadToSessionType</key><string>Aqua</string>
<key>StandardOutPath</key><string>$LOG_DIR/brainmini.out.log</string>
<key>StandardErrorPath</key><string>$LOG_DIR/brainmini.err.log</string>
</dict></plist>"
  fi
}

magnitude_ready() {
  local mag="$1"
  [ -x "$mag" ] || return 1
  for i in $(seq 1 45); do
    if "$mag" status 2>/dev/null | grep -q "Ready"; then return 0; fi
    sleep 1
  done
  return 1
}

setup_model() {
  local mag="$HOME/.magnitude/bin/magnitude"
  if [ ! -x "$mag" ] && [ -n "${MAG_APP:-}" ] && [ -x "$MAG_APP/Contents/Resources/magnitude" ]; then mag="$MAG_APP/Contents/Resources/magnitude"; fi
  if [ ! -x "$mag" ]; then mag="/Applications/Magnitude.app/Contents/Resources/magnitude"; fi
  if [ ! -x "$mag" ]; then
    if [ "$SKIP_MODEL" = 1 ] || [ "$SKIP_DEPS" = 1 ]; then warn "Magnitude CLI no disponible; modelo omitido"; return 0; fi
    warn "Magnitude CLI no disponible; no se puede descargar el modelo ahora"
    return 0
  fi
  if [ "$SKIP_MODEL" = 1 ]; then
    ok "Descarga de modelo omitida (--skip-model)"
    return 0
  fi
  step "Modelo local Qwen 3.5 4B (Magnitude)"
  if ! magnitude_ready "$mag"; then
    if [ -n "${MAG_APP:-}" ] && [ -d "$MAG_APP" ] && [ "$DRY_RUN" = 0 ]; then open -g -a "$MAG_APP" 2>/dev/null || true; fi
    if ! magnitude_ready "$mag"; then
      warn "El servicio Magnitude no está listo (completa la bienvenida de Magnitude y vuelve a ejecutar el instalador), o descarga el modelo con:"
      warn "  $mag models pull unsloth/Qwen3.5-4B-MTP-GGUF --context 8192"
      return 0
    fi
  fi
  local cfg="$HOME/.magnitude/config.json"
  local models_dir=""
  if [ -n "$MODELS_DIR_OVERRIDE" ]; then models_dir="$MODELS_DIR_OVERRIDE"; fi
  if [ "$DRY_RUN" = 1 ]; then echo "  [dry-run] preparar directorio de modelos y descargar Qwen 3.5 4B"; return 0; fi
  models_dir="$("$PYTHON" - "$cfg" "$HOME" "$models_dir" <<'PY'
import json, os, sys
path, home, override = sys.argv[1], sys.argv[2], sys.argv[3]
data = {}
if os.path.isfile(path):
    try: data = json.load(open(path))
    except Exception: data = {}
current = data.get("modelsDirectory") if isinstance(data, dict) else None
if override:
    chosen = os.path.expanduser(override)
    try:
        os.makedirs(chosen, exist_ok=True)
    except OSError:
        print("__MISSING__:" + chosen); sys.exit(0)
    data["modelsDirectory"] = chosen
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    tmp = path + ".tmp"
    json.dump(data, open(tmp, "w"), indent=2, ensure_ascii=False)
    os.replace(tmp, path)
    print("__SET__:" + chosen)
elif current and isinstance(current, str):
    chosen = os.path.expanduser(current)
    parent = os.path.dirname(chosen) or "/"
    if not os.path.isdir(parent) or not os.access(parent, os.W_OK):
        print("__MISSING__:" + chosen); sys.exit(0)
    print(chosen)
else:
    print("__DEFAULT__")
PY
)"
  case "$models_dir" in
    __MISSING__:*)
      warn "El directorio de modelos configurado no está disponible: ${models_dir#__MISSING__:}"
      warn "Conecta el volumen y reintenta, o ejecuta con --models-dir ~/Library/Application\\ Support/BrainMini/Models"
      return 0 ;;
    __SET__:*)
      models_dir="${models_dir#__SET__:}"
      ok "Directorio de modelos configurado: $models_dir"
      if [ "$DRY_RUN" = 0 ] && [ -n "${MAG_APP:-}" ]; then
        pkill -x Magnitude 2>/dev/null || true; sleep 1
        open -g -a "$MAG_APP" 2>/dev/null || true
        magnitude_ready "$mag" || warn "Magnitude no recargó el directorio todavía; reinícialo antes de descargar el modelo"
      fi ;;
    __DEFAULT__)
      ok "Usando el directorio de modelos por defecto de Magnitude" ;;
    *)
      ok "Directorio de modelos: $models_dir" ;;
  esac
  local list_json="$TMP/models-list.json" model_id=""
  if "$mag" models list --json > "$list_json" 2>/dev/null; then
    model_id="$("$PYTHON" - "$list_json" <<'PY'
import json, sys
try: data = json.load(open(sys.argv[1]))
except Exception: raise SystemExit(0)
for m in data.get("models", []):
    if not isinstance(m, dict): continue
    tag = (m.get("acquisitionState") or {}).get("_tag")
    mid = m.get("modelId") or ""
    if tag == "Installed" and "Qwen3.5-4B" in mid:
        print(mid); break
PY
)"
  fi
  if [ -n "$model_id" ]; then
    ok "Modelo Qwen 3.5 4B ya instalado: $model_id"
  else
    step "Descargando Qwen 3.5 4B (~5.6 GB) con Magnitude…"
    local pull_json="$LOG_DIR/model-pull.json"
    if "$mag" models pull "unsloth/Qwen3.5-4B-MTP-GGUF" --context 8192 --json > "$pull_json" 2> "$LOG_DIR/model-pull.err"; then
      ok "Descarga del modelo completada"
    else
      warn "La descarga con --context 8192 falló; reintentando con contexto automático…"
      if "$mag" models pull "unsloth/Qwen3.5-4B-MTP-GGUF" --json > "$pull_json" 2>> "$LOG_DIR/model-pull.err"; then
        ok "Descarga del modelo completada"
      else
        warn "No se pudo descargar el modelo ahora. Log: $LOG_DIR/model-pull.err"
        warn "Puedes descargarlo después con: $mag models pull unsloth/Qwen3.5-4B-MTP-GGUF --context 8192"
        return 0
      fi
    fi
    if "$mag" models list --json > "$list_json" 2>/dev/null; then
      model_id="$("$PYTHON" - "$list_json" "$pull_json" <<'PY'
import json, sys
def installed(path):
    try: data = json.load(open(path))
    except Exception: return ""
    for m in data.get("models", []):
        if not isinstance(m, dict): continue
        tag = (m.get("acquisitionState") or {}).get("_tag")
        mid = m.get("modelId") or ""
        if tag == "Installed" and "Qwen3.5-4B" in mid:
            return mid
    return ""
mid = installed(sys.argv[1])
if not mid:
    try:
        raw = json.load(open(sys.argv[2]))
    except Exception: raw = {}
    if isinstance(raw, dict):
        mid = raw.get("modelId") or raw.get("model_id") or ""
print(mid)
PY
)"
    fi
  fi
  if [ -n "$model_id" ]; then
    "$PYTHON" - "$APP_SUPPORT/config.json" "$model_id" <<'PY'
import json, os, sys
path, model_id = sys.argv[1], sys.argv[2]
data = {}
if os.path.isfile(path):
    try: data = json.load(open(path))
    except Exception: data = {}
data["model_id"] = model_id
data.setdefault("endpoint", "http://127.0.0.1:10100/inference/v1")
data.setdefault("profile", "auto")
os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
tmp = path + ".tmp"
json.dump(data, open(tmp, "w"), indent=2, ensure_ascii=False)
os.replace(tmp, path)
PY
    ok "Modelo guardado en config: $model_id"
  else
    warn "No se pudo determinar el ID del modelo descargado; revisa: $mag models list"
  fi
}

finish_permissions() {
  if [ "$NO_LAUNCH" = 1 ]; then
    ok "Apps no abiertas (--no-launch)"
    return 0
  fi
  step "Permisos y primer arranque"
  local app="${BRAIN_APP:-$APP_DIR}"
  for candidate in "$MAG_APP" "$MFC_APP" "$AL_APP" "${TURBO_APP:-}"; do
    if [ -n "$candidate" ] && [ -d "$candidate" ] && [ "$DRY_RUN" = 0 ]; then open -g "$candidate" 2>/dev/null || true; fi
  done
  cat <<'EOF'

Permisos recomendados (solo la primera vez):
  1. Si AlDente, Macs Fan Control o Turbo Boost Switcher piden instalar su helper/kext o contraseña de administrador, acepta.
  2. Brain Mini necesita Accesibilidad y Automatización (System Events) para el botón de Turbo Boost.

EOF
  if [ "$DRY_RUN" = 0 ] && [ "$BRAIN_APP_INSTALLED_BY_PACK" = 1 ] && [ -x "$app/Contents/MacOS/BrainMini" ] && ( : </dev/tty ) 2>/dev/null && [ -t 1 ]; then
    printf 'Se abrirá Brain Mini para conceder los permisos (pulsa Cerrar cuando termines)…\n'
    open -n -W -a "$app" --args --onboard 2>/dev/null || true
  else
    printf 'Cuando quieras, ejecuta: brain-mini permissions\n'
  fi
  if [ "$NO_AGENTS" = 0 ] && [ "$BRAIN_APP_INSTALLED_BY_PACK" = 1 ]; then
    bootstrap_agent "com.daybyday.brain-mini"
  fi
}

summary() {
  cat <<EOF

${GREEN}Brain Mini instalado.${RESET}
  Runtime:  $RUNTIME
  App:      ${BRAIN_APP:-$APP_DIR}
  CLI:      $CLI_PATH
  Logs:     $LOG_DIR

Uso:
  • Abre Brain Mini en la barra de menús (icono del cerebro). Botón «Poner en modo IA Local» / «Volver a modo diario».
  • Botón ✨ en el pie: abrir Magnitude (chat con la IA local).
  • CLI: brain-mini status | brain-mini mode local-ai|daily | brain-mini ask "pregunta" | brain-mini doctor
  • Panel local: botón Panel en Brain Mini o: python3 "$RUNTIME/dashboard.py" --approve
  • Permisos: brain-mini permissions
  • Desinstalar: bash "$APP_SUPPORT/uninstall.sh"
EOF
}

main() {
  printf '%sBrain Mini · instalador macOS%s\n' "$BLUE" "$RESET"
  local version arch
  version="$(sw_vers -productVersion 2>/dev/null || echo 0)"
  case "$version" in [0-9].*|1[0-4].*) fail "Se necesita macOS 15 o superior (este Mac tiene $version) por Magnitude";; esac
  arch="$(uname -m)"
  ok "macOS $version · $arch"
  if [ "$SKIP_DEPS" = 0 ]; then start_sudo; fi
  ensure_python
  if [ "$SKIP_DEPS" = 0 ]; then
    install_magnitude
    install_macs_fan
    install_aldente
    install_turbo_boost
  else
    ok "Apps de terceros omitidas (--skip-deps)"
    MAG_APP="$(find_app dev.magnitude.desktop "Magnitude.app" || true)"
    MFC_APP="$(find_app com.crystalidea.macsfancontrol "Macs Fan Control.app" || true)"
    AL_APP="$(find_app com.apphousekitchen.aldente-pro "AlDente.app" || true)"
    TURBO_APP="$(find_app rugarciap.com.Turbo-Boost-Switcher "Turbo Boost Switcher.app" || true)"
  fi
  install_heatprotect
  install_runtime
  install_brain_mini_app
  install_agents
  setup_model
  finish_permissions
  summary
}

main "$@"
