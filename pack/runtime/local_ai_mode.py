#!/usr/bin/env python3
"""Prepara el Mac para IA local o vuelve al modo diario.

Uso:
  local_ai_mode.py apply | local_ai   aplica el perfil local_ai
  local_ai_mode.py daily              aplica el perfil diario
  local_ai_mode.py status             muestra el estado actual sin modificar nada
"""
import argparse
import base64
import json
import os
import pathlib
import re
import subprocess
import sys
import time

HERE = pathlib.Path(__file__).resolve().parent
CONFIG_PATH = HERE / "local_ai_mode.json"
DEFAULTS = "/usr/bin/defaults"
IOREG = "/usr/sbin/ioreg"
OPEN = "/usr/bin/open"
KILLALL = "/usr/bin/killall"
PGREP = "/usr/bin/pgrep"
BASH = "/bin/bash"
OSASCRIPT = "/usr/bin/osascript"


def expand(path):
    return os.path.expanduser(str(path))


def resolve_app(configured, app_name):
    candidates = []
    if configured:
        configured = expand(configured)
        candidates.append(configured)
    candidates.append("/Applications/" + app_name)
    candidates.append(os.path.expanduser("~/Applications/" + app_name))
    for candidate in candidates:
        if candidate and os.path.exists(candidate):
            return candidate
    return candidates[0] if candidates else app_name


def debug_log(message):
    try:
        path = os.path.expanduser("~/.config/local_ai_mode.log")
        os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
        with open(path, "a", encoding="utf-8") as fh:
            fh.write(f"{time.strftime('%Y-%m-%d %H:%M:%S')} {message}\n")
    except OSError:
        pass


def load_config():
    with open(CONFIG_PATH, encoding="utf-8") as fh:
        raw = json.load(fh)
    raw_profiles = raw.get("profiles") or {}
    legacy_battery = raw.get("battery") or {}
    legacy_fans = raw.get("fans") or {}
    defaults = {
        "local_ai": {
            "charge_limit_percent": 70,
            "battery_max_temperature_c": 30,
            "battery_resume_temperature_c": 28,
            "fan_start_temperature_c": 55,
            "fan_max_temperature_c": 85,
            "turbo_boost": False,
        },
        "daily": {
            "charge_limit_percent": 70,
            "battery_max_temperature_c": 35,
            "battery_resume_temperature_c": 33,
            "fan_start_temperature_c": 55,
            "fan_max_temperature_c": 90,
            "turbo_boost": True,
        },
    }
    profiles = {}
    for name in ("local_ai", "daily"):
        p = raw_profiles.get(name) or {}
        d = defaults[name]
        profiles[name] = {
            "charge_limit": int(p.get("charge_limit_percent", legacy_battery.get("charge_limit_percent", d["charge_limit_percent"]))),
            "battery_max": int(p.get("battery_max_temperature_c", legacy_battery.get("max_temperature_c", d["battery_max_temperature_c"]))),
            "battery_resume": int(p.get("battery_resume_temperature_c", legacy_battery.get("resume_temperature_c", d["battery_resume_temperature_c"]))),
            "fan_start": int(p.get("fan_start_temperature_c", legacy_fans.get("start_temperature_c", d["fan_start_temperature_c"]))),
            "fan_max": int(p.get("fan_max_temperature_c", legacy_fans.get("max_temperature_c", d["fan_max_temperature_c"]))),
            "turbo_boost": bool(p.get("turbo_boost", d["turbo_boost"])),
        }
    return {
        "profiles": profiles,
        "sensor_key": str(raw.get("sensor_key", legacy_fans.get("sensor_key", "cpucoreavg"))),
        "sensor_label": str(raw.get("sensor_label", legacy_fans.get("sensor_label", "CPU Core (average)"))),
        "fan_count": int(raw.get("fan_count", legacy_fans.get("fan_count", 2))),
        "heatprotect_conf": expand(raw.get("heatprotect_conf", "~/.config/heatprotect.conf")),
        "heatprotect_script": expand(raw.get("heatprotect_script", "~/bin/heat-protect.sh")),
        "fan_control_domain": str(raw.get("fan_control_domain", "com.crystalidea.macsfancontrol")),
        "fan_control_app": resolve_app(raw.get("fan_control_app", ""), "Macs Fan Control.app"),
        "aldente_app": resolve_app(raw.get("aldente_app", ""), "AlDente.app"),
        "aldente_domains": list(raw.get("aldente_domains") or ["com.apphousekitchen.aldente-pro", "com.apphousekitchen.aldente"]),
        "turbo_app": resolve_app(raw.get("turbo_boost_app", ""), "Turbo Boost Switcher.app"),
        "turbo_process": os.path.splitext(os.path.basename(str(raw.get("turbo_boost_app", "Turbo Boost Switcher.app")).rstrip("/")))[0] or "Turbo Boost Switcher",
        "turbo_boost_supported": bool(raw.get("turbo_boost_supported", True)),
        "state_file": expand(raw.get("state_file", "~/.config/local_ai_mode.state")),
    }


def run(cmd, timeout=20):
    return subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=timeout)


def defaults_read(domain, key):
    r = run([DEFAULTS, "read", domain, key])
    if r.returncode != 0:
        return None
    return r.stdout.strip().strip('"')


def defaults_write_string(domain, key, value):
    r = run([DEFAULTS, "write", domain, key, "-string", str(value)])
    if r.returncode != 0:
        raise RuntimeError(f"defaults write {domain} {key}: {r.stderr.strip()}")


def defaults_write_int(domain, key, value):
    r = run([DEFAULTS, "write", domain, key, "-int", str(int(value))])
    if r.returncode != 0:
        raise RuntimeError(f"defaults write {domain} {key}: {r.stderr.strip()}")


def defaults_write_bool(domain, key, value):
    r = run([DEFAULTS, "write", domain, key, "-bool", "true" if value else "false"])
    if r.returncode != 0:
        raise RuntimeError(f"defaults write {domain} {key}: {r.stderr.strip()}")


def process_pids(pattern):
    r = run([PGREP, "-f", pattern])
    if r.returncode != 0:
        return []
    return [int(x) for x in r.stdout.split() if x.strip().isdigit()]


def wait_until(predicate, timeout=6.0, interval=0.2):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if predicate():
            return True
        time.sleep(interval)
    return predicate()


def read_battery():
    r = run([IOREG, "-rn", "AppleSmartBattery", "-w0"])
    out = r.stdout if r.returncode == 0 else ""
    temp = None
    m = re.search(r'"Temperature"\s*=\s*(\d+)', out)
    if m:
        temp = round(int(m.group(1)) / 100.0, 2)
    soc = None
    m = re.search(r'"UISoc"=(\d+)', out)
    if m:
        soc = int(m.group(1))
    # IsCharging puede seguir en Yes con la carga retenida por AlDente.
    # La corriente real del cargador (ChargerData.ChargingCurrent) es la señal fiable.
    charging_ma = None
    m = re.search(r'"ChargerData"\s*=\s*\{[^}]*"ChargingCurrent"\s*=\s*(\d+)', out)
    if m:
        charging_ma = int(m.group(1))
    flag_charging = None
    m = re.search(r'"IsCharging"\s*=\s*(Yes|No)', out)
    if m:
        flag_charging = m.group(1) == "Yes"
    if charging_ma is not None:
        charging = charging_ma > 50
    else:
        charging = flag_charging
    plugged = None
    m = re.search(r'"ExternalConnected"\s*=\s*(Yes|No)', out)
    if m:
        plugged = m.group(1) == "Yes"
    return {
        "temperature_c": temp,
        "percent": soc,
        "charging": charging,
        "charging_current_ma": charging_ma,
        "is_charging_flag": flag_charging,
        "plugged": plugged,
    }


def read_heatprotect_conf(path):
    values = {}
    if os.path.isfile(path):
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                line = line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                values[k.strip()] = v.split("#", 1)[0].strip()
    return values


def write_heatprotect_conf(path, settings, existing):
    notify = existing.get("NOTIFY", "1")
    content = (
        "# Protección térmica AlDente (editable también desde la barra de menús)\n"
        "ENABLED=1\n"
        f"NOTIFY={notify}\n"
        f"MAX_TEMP={settings['battery_max']}\n"
        f"RESUME_TEMP={settings['battery_resume']}\n"
        f"CHARGE_LIMIT={settings['charge_limit']}\n"
    )
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    tmp = f"{path}.tmp-{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(content)
    os.replace(tmp, path)


def read_profile(cfg):
    try:
        with open(cfg["state_file"], encoding="utf-8") as fh:
            value = fh.read().strip().lower()
        if value in ("local_ai", "daily"):
            return value
    except OSError:
        pass
    return None


def write_profile(cfg, profile):
    os.makedirs(os.path.dirname(cfg["state_file"]) or ".", exist_ok=True)
    tmp = f"{cfg['state_file']}.tmp-{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(profile + "\n")
    os.replace(tmp, cfg["state_file"])


def aldente_binary(cfg):
    app = cfg["aldente_app"]
    return os.path.join(app, "Contents/MacOS/AlDente") if app.startswith("/") else app


def aldente_available(cfg):
    return os.path.isdir(cfg["aldente_app"]) and os.path.isfile(aldente_binary(cfg))


def aldente_ready(cfg, charge_limit):
    running = bool(process_pids(aldente_binary(cfg)))
    values = [defaults_read(d, "chargeVal") for d in cfg["aldente_domains"]]
    allow = [defaults_read(d, "allowChargeLimitsBelow80") for d in cfg["aldente_domains"]]
    ok_values = all(v is not None and v.isdigit() and int(v) == charge_limit for v in values)
    ok_allow = all(v is not None and v.lower() in ("1", "true", "yes") for v in allow)
    return running, ok_values, ok_allow, values, allow


def apply_aldente(cfg, settings, changes, warnings=None):
    target = settings["charge_limit"]
    if not aldente_available(cfg):
        if warnings is not None:
            warnings.append("AlDente no instalado; límite de carga omitido.")
        return
    running, ok_values, ok_allow, _, _ = aldente_ready(cfg, target)
    if running and ok_values and ok_allow:
        return
    run([KILLALL, "AlDente"])
    wait_until(lambda: not process_pids(aldente_binary(cfg)), timeout=5)
    time.sleep(0.8)
    for domain in cfg["aldente_domains"]:
        defaults_write_bool(domain, "allowChargeLimitsBelow80", True)
        defaults_write_int(domain, "chargeVal", target)
    r = run([OPEN, "-g", "-a", cfg["aldente_app"]])
    if r.returncode != 0:
        raise RuntimeError(f"No se pudo abrir AlDente: {r.stderr.strip()}")
    if not wait_until(lambda: bool(process_pids(aldente_binary(cfg))), timeout=6):
        raise RuntimeError("AlDente no arrancó")
    time.sleep(1.2)
    changes.append(f"AlDente: límite {target}% (allowChargeLimitsBelow80=true)")


def fan_preset_string(cfg, settings):
    entry = f"2,{cfg['sensor_key']},{settings['fan_start']},{settings['fan_max']}"
    raw = "UNSAVED|" + "|".join([entry] * max(1, cfg["fan_count"]))
    return "Unsaved:" + base64.b64encode(raw.encode()).decode(), raw


def decode_preset(value):
    if not isinstance(value, str):
        return None
    if value.startswith("Unsaved:"):
        try:
            return base64.b64decode(value.split(":", 1)[1]).decode("utf-8", "replace")
        except Exception:
            return None
    return None


def apply_fans(cfg, settings, changes, warnings=None):
    target, _ = fan_preset_string(cfg, settings)
    domain = cfg["fan_control_domain"]
    app = cfg["fan_control_app"]
    if not os.path.isdir(app):
        if warnings is not None:
            warnings.append("Macs Fan Control no instalado; curva de ventiladores omitida.")
        return
    app_pattern = app + "/Contents/MacOS/Macs Fan Control"
    running = bool(process_pids(app_pattern))
    current = defaults_read(domain, "ActivePreset")
    if running and current == target:
        return
    run([KILLALL, "Macs Fan Control"])
    wait_until(lambda: not process_pids(app_pattern), timeout=5)
    time.sleep(1.0)
    defaults_write_string(domain, "ActivePreset", target)
    r = run([OPEN, "-g", app])
    if r.returncode != 0:
        raise RuntimeError(f"No se pudo abrir Macs Fan Control: {r.stderr.strip()}")
    if not wait_until(lambda: bool(process_pids(app_pattern)), timeout=6):
        raise RuntimeError("Macs Fan Control no arrancó")
    time.sleep(1.5)
    written = defaults_read(domain, "ActivePreset")
    if written != target:
        raise RuntimeError(f"Macs Fan Control no conservó la configuración: {written!r}")
    changes.append(
        f"Ventiladores: {cfg['sensor_label']} ({settings['fan_start']}→{settings['fan_max']} °C), {cfg['fan_count']} ventiladores"
    )


def osascript(script, timeout=15):
    return run([OSASCRIPT, "-e", script], timeout=timeout)


def turbo_process_running(cfg):
    return bool(process_pids("Turbo Boost Switcher.app/Contents/MacOS/Turbo Boost Switcher"))


def turbo_quote(text):
    return text.replace("\\", "\\\\").replace('"', '\\"')


def turbo_state(cfg):
    app = turbo_quote(cfg.get("turbo_process") or "Turbo Boost Switcher")
    script = (
        'tell application "System Events"\n'
        f'  tell process "{app}"\n'
        '    return title of menu bar item 1 of menu bar 2 as string\n'
        '  end tell\n'
        'end tell'
    )
    r = osascript(script, timeout=10)
    if r.returncode != 0:
        err = (r.stderr.strip() or r.stdout.strip() or "osascript falló")
        debug_log(f"turbo_state error: {err}")
        return None, err
    value = r.stdout.strip()
    if value.startswith("On"):
        return True, None
    if value.startswith("Off"):
        return False, None
    return None, f"estado inesperado: {value!r}"


def apply_turbo_boost(cfg, wanted, changes, warnings):
    try:
        if not cfg.get("turbo_boost_supported", True):
            return None
        if not os.path.isdir(cfg["turbo_app"]):
            if wanted and warnings is not None:
                warnings.append("Turbo Boost Switcher no instalado; Turbo Boost no gestionado.")
            return None
        if not turbo_process_running(cfg):
            r = run([OPEN, "-g", "-a", cfg["turbo_app"]])
            if r.returncode != 0:
                warnings.append(f"Turbo Boost: no se pudo abrir {cfg['turbo_app']}: {r.stderr.strip()}")
                return None
            wait_until(lambda: turbo_process_running(cfg), timeout=6)
            time.sleep(1.5)
        state, err = turbo_state(cfg)
        if state is None:
            warnings.append(f"Turbo Boost: no se pudo consultar el estado ({err})")
            return None
        if state == wanted:
            return state
        app = turbo_quote(cfg.get("turbo_process") or "Turbo Boost Switcher")
        script = (
            'tell application "System Events"\n'
            f'  tell process "{app}"\n'
            '    click menu bar item 1 of menu bar 2\n'
            '  end tell\n'
            '  delay 0.35\n'
            f'  tell process "{app}"\n'
            '    click menu item 1 of menu 1 of menu bar item 1 of menu bar 2\n'
            '  end tell\n'
            'end tell'
        )
        r = osascript(script, timeout=15)
        if r.returncode != 0:
            err = (r.stderr.strip() or r.stdout.strip())
            debug_log(f"turbo_toggle error: {err}")
            warnings.append(f"Turbo Boost: no se pudo cambiar el estado ({err})")
            return state
        deadline = time.monotonic() + (12.0 if not wanted else 4.0)
        new_state = state
        while time.monotonic() < deadline:
            time.sleep(0.5)
            new_state, _ = turbo_state(cfg)
            if new_state == wanted:
                break
        if new_state != wanted:
            warnings.append("Turbo Boost: el estado no cambió (revisa permisos de Turbo Boost Switcher)")
            return new_state
        changes.append("Turbo Boost: activado" if wanted else "Turbo Boost: desactivado")
        return new_state
    except Exception as exc:
        warnings.append(f"Turbo Boost: {exc}")
        return None


def status_payload(cfg):
    settings = cfg["profiles"]["local_ai"]
    battery = read_battery()
    hp = read_heatprotect_conf(cfg["heatprotect_conf"])
    state_path = os.path.join(os.path.dirname(cfg["heatprotect_conf"]), "heatprotect.state")
    state = None
    if os.path.isfile(state_path):
        state = open(state_path, encoding="utf-8").read().strip() or None
    ald_running, _, ok_allow, ald_vals, ald_allow = aldente_ready(cfg, settings["charge_limit"])
    preset = defaults_read(cfg["fan_control_domain"], "ActivePreset")
    fan_running = bool(process_pids(cfg["fan_control_app"] + "/Contents/MacOS/Macs Fan Control"))
    turbo = None
    turbo_error = None
    if cfg.get("turbo_boost_supported", True) and os.path.isdir(cfg["turbo_app"]) and turbo_process_running(cfg):
        turbo, turbo_error = turbo_state(cfg)
    return {
        "profile": read_profile(cfg),
        "battery": battery,
        "heatprotect": {
            "conf": hp,
            "state": state,
            "active": hp.get("ENABLED") == "1",
            "max_temperature_c": int(hp.get("MAX_TEMP", 0) or 0),
            "resume_temperature_c": int(hp.get("RESUME_TEMP", 0) or 0),
            "charge_limit_percent": int(hp.get("CHARGE_LIMIT", 0) or 0),
        },
        "aldente": {
            "running": ald_running,
            "charge_val": [int(v) if v and v.isdigit() else None for v in ald_vals],
            "allow_charge_limits_below_80": ok_allow,
            "raw_allow": ald_allow,
        },
        "fans": {
            "running": fan_running,
            "active_preset": preset,
            "decoded_preset": decode_preset(preset),
            "expected_sensor": cfg["sensor_label"],
        },
        "turbo_boost": {
            "supported": bool(cfg.get("turbo_boost_supported", True)),
            "running": turbo_process_running(cfg),
            "enabled": turbo,
            "error": turbo_error,
        },
    }


def apply_profile(cfg, profile_name):
    settings = cfg["profiles"][profile_name]
    changes = []
    warnings = []
    try:
        existing = read_heatprotect_conf(cfg["heatprotect_conf"])
        write_heatprotect_conf(cfg["heatprotect_conf"], settings, existing)
        changes.append(
            f"Protección térmica: batería {settings['battery_max']} °C (reanuda {settings['battery_resume']} °C), carga {settings['charge_limit']}%"
        )

        apply_aldente(cfg, settings, changes, warnings)

        hp_script = cfg["heatprotect_script"]
        if os.path.isfile(hp_script):
            r = run([BASH, hp_script], timeout=30)
            if r.returncode != 0:
                raise RuntimeError(f"heat-protect.sh falló: {r.stderr.strip() or r.stdout.strip()}")
        time.sleep(1.5)

        apply_fans(cfg, settings, changes, warnings)
        turbo_enabled = apply_turbo_boost(cfg, settings["turbo_boost"], changes, warnings)
        time.sleep(1.0)

        write_profile(cfg, profile_name)
        payload = status_payload(cfg)
        payload["profile"] = profile_name
        payload["applied"] = {
            "profile": profile_name,
            "charge_limit_percent": settings["charge_limit"],
            "battery_max_temperature_c": settings["battery_max"],
            "battery_resume_temperature_c": settings["battery_resume"],
            "fan_start_temperature_c": settings["fan_start"],
            "fan_max_temperature_c": settings["fan_max"],
            "turbo_boost": settings["turbo_boost"],
            "turbo_boost_state": turbo_enabled,
        }
        payload["fans"]["expected_start_c"] = settings["fan_start"]
        payload["fans"]["expected_max_c"] = settings["fan_max"]
        payload["warnings"] = warnings
        print(json.dumps({"ok": True, "changes": changes, **payload}, ensure_ascii=False, indent=2))
        return 0
    except Exception as exc:
        print(json.dumps({"ok": False, "error": str(exc), "changes": changes, "warnings": warnings}, ensure_ascii=False, indent=2))
        return 1


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=["status", "apply", "local_ai", "daily"], nargs="?", default="status")
    args = parser.parse_args()
    cfg = load_config()
    if args.command == "status":
        print(json.dumps({"ok": True, **status_payload(cfg)}, ensure_ascii=False, indent=2))
        return 0
    profile = "daily" if args.command == "daily" else "local_ai"
    return apply_profile(cfg, profile)


if __name__ == "__main__":
    sys.exit(main())
