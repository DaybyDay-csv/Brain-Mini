import Cocoa

// HeatProtectBar: barra de menús para la temperatura de la batería en macOS.
// Muestra temperatura, salud y potencia; permite ajustar el límite térmico y el
// límite de carga, pausar/reanudar la carga y ver el registro.
// Licencia MIT. DayByDay Consulting, 2026.

let home = NSHomeDirectory()
let confPath = home + "/.config/heatprotect.conf"
let logPath = home + "/Library/Logs/heatprotect.log"
let statePath = home + "/.config/heatprotect.state"
let aldenteDomains = ["com.apphousekitchen.aldente-pro", "com.apphousekitchen.aldente"]

func shell(_ args: [String]) -> String {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: args[0])
    p.arguments = Array(args.dropFirst())
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return "" }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return String(data: data, encoding: .utf8) ?? ""
}

struct Battery {
    var temp: Double = 0
    var soc: Int = 0
    var charging = false
    var plugged = false
    var maxCap: Int = 0
    var designCap: Int = 0
    var cycles: Int = 0
    var voltageMV: Double = 0
    var amperageMA: Double = 0
    var adapterWatts: Int = 0
}

func numberAfter(_ line: String, key: String) -> String {
    var r = line.range(of: "\"\(key)\" = ")
    if r == nil { r = line.range(of: "\"\(key)\"=") }
    guard let r = r else { return "" }
    let rest = line[r.upperBound...]
    var out = ""
    for ch in rest {
        if ch.isNumber || ch == "-" || ch == "." { out.append(ch) } else { break }
    }
    return out
}

func readBattery() -> Battery {
    var b = Battery()
    let out = shell(["/usr/sbin/ioreg", "-rn", "AppleSmartBattery", "-w0"])
    for raw in out.split(separator: "\n") {
        let s = raw.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("\"Temperature\" =") {
            if let v = Double(numberAfter(s, key: "Temperature")) { b.temp = v / 100.0 }
        } else if s.hasPrefix("\"BatteryData\" =") {
            if let r = s.range(of: "\"UISoc\"=") {
                var num = ""
                for ch in s[r.upperBound...] { if ch.isNumber { num.append(ch) } else { break } }
                b.soc = Int(num) ?? 0
            }
        } else if s.hasPrefix("\"IsCharging\" =") {
            b.charging = s.contains("Yes")
        } else if s.hasPrefix("\"ExternalConnected\" =") {
            b.plugged = s.contains("Yes")
        } else if s.hasPrefix("\"MaxCapacity\" =") {
            b.maxCap = Int(numberAfter(s, key: "MaxCapacity")) ?? 0
        } else if s.hasPrefix("\"DesignCapacity\" =") {
            b.designCap = Int(numberAfter(s, key: "DesignCapacity")) ?? 0
        } else if s.hasPrefix("\"CycleCount\" =") {
            b.cycles = Int(numberAfter(s, key: "CycleCount")) ?? 0
        } else if s.hasPrefix("\"Voltage\" =") {
            b.voltageMV = Double(numberAfter(s, key: "Voltage")) ?? 0
        } else if s.hasPrefix("\"LegacyBatteryInfo\" =") {
            let amp = numberAfter(s, key: "Amperage")
            if let v = Double(amp) {
                b.amperageMA = v > 1e18 ? v - 1.8446744073709552e19 : v
            }
        } else if s.hasPrefix("\"AdapterDetails\" =") || s.hasPrefix("\"AppleRawAdapterDetails\" =") {
            if let r = s.range(of: "\"Watts\"=") {
                let rest = s[r.upperBound...]
                var num = ""
                for ch in rest { if ch.isNumber { num.append(ch) } else { break } }
                if let w = Int(num), w > b.adapterWatts { b.adapterWatts = w }
            }
        }
    }
    return b
}

struct Conf {
    var enabled = 1
    var notify = 1
    var maxTemp = 35
    var resumeTemp = 33
    var chargeLimit = 60
}

func readConf() -> Conf {
    var c = Conf()
    if let txt = try? String(contentsOfFile: confPath, encoding: .utf8) {
        for raw in txt.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.hasPrefix("#"), let eq = line.firstIndex(of: "=") else { continue }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces)
            let valRaw = line[line.index(after: eq)...].split(separator: "#").first.map(String.init) ?? ""
            let n = Int(valRaw.trimmingCharacters(in: .whitespaces)) ?? -1
            switch key {
            case "ENABLED": c.enabled = n
            case "NOTIFY": c.notify = n
            case "MAX_TEMP": if n > 0 { c.maxTemp = n }
            case "RESUME_TEMP": if n > 0 { c.resumeTemp = n }
            case "CHARGE_LIMIT": if n > 0 { c.chargeLimit = n }
            default: break
            }
        }
    }
    return c
}

func writeConf(_ c: Conf) {
    let txt = """
    # Protección térmica AlDente (editable también desde la barra de menús)
    ENABLED=\(c.enabled)
    NOTIFY=\(c.notify)
    MAX_TEMP=\(c.maxTemp)
    RESUME_TEMP=\(c.resumeTemp)
    CHARGE_LIMIT=\(c.chargeLimit)
    """
    try? txt.write(toFile: confPath, atomically: true, encoding: .utf8)
}

func aldenteRunning() -> Bool {
    !shell(["/usr/bin/pgrep", "-x", "AlDente"]).trimmingCharacters(in: .whitespaces).isEmpty
}

func setChargeVal(_ v: Int) {
    for d in aldenteDomains {
        _ = shell(["/usr/bin/defaults", "write", d, "chargeVal", "-int", String(v)])
    }
}

func restartAldente() {
    _ = shell(["/usr/bin/killall", "AlDente"])
    usleep(1_200_000)
    _ = shell(["/usr/bin/open", "-a", "AlDente"])
}

func currentChargeVal() -> Int {
    for d in aldenteDomains {
        let s = shell(["/usr/bin/defaults", "read", d, "chargeVal"]).trimmingCharacters(in: .whitespacesAndNewlines)
        if let v = Int(s) { return v }
    }
    return 0
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var item: NSStatusItem!
    var timer: Timer?
    var lastBattery = Battery()

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in self.refresh() }
    }

    func cooling() -> Bool {
        (try? String(contentsOfFile: statePath, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) == "cooling"
    }

    func refresh() {
        let b = readBattery()
        let c = readConf()
        lastBattery = b
        let over = b.temp >= Double(c.maxTemp)
        let icon = cooling() ? "❄️" : (over ? "🔥" : "🌡")
        let t = String(format: "%.1f", b.temp).replacingOccurrences(of: ".", with: ",")
        item.button?.title = "\(icon) \(t)°C"
        item.menu = buildMenu(b, c)
    }

    func fmtWatts(_ b: Battery) -> String {
        let w = b.voltageMV * b.amperageMA / 1_000_000.0
        return String(format: "%+.1f W", w)
    }

    func healthPct(_ b: Battery) -> String {
        guard b.designCap > 0 else { return "—" }
        let h = Double(b.maxCap) / Double(b.designCap) * 100.0
        return String(format: "%.0f %%", h)
    }

    func stateText(_ b: Battery) -> String {
        if b.charging { return "cargando" }
        if cooling() { return "enfriando (carga pausada)" }
        if b.plugged { return "en pausa" }
        return "desenchufado"
    }

    func buildMenu(_ b: Battery, _ c: Conf) -> NSMenu {
        let m = NSMenu()

        m.addItem(disabled("Batería: \(b.soc) % · \(String(format: "%.1f", b.temp).replacingOccurrences(of: ".", with: ",")) °C · \(fmtWatts(b))"))
        m.addItem(disabled("Estado: \(stateText(b)) · cargador \(b.plugged && b.adapterWatts > 0 ? "\(b.adapterWatts) W" : "—")"))
        m.addItem(disabled("Salud: \(healthPct(b)) (\(b.maxCap)/\(b.designCap) mAh) · \(b.cycles) ciclos"))
        m.addItem(.separator())

        let limItem = NSMenuItem(title: "Límite térmico: \(c.maxTemp) °C (reanuda a \(c.resumeTemp) °C)", action: nil, keyEquivalent: "")
        limItem.isEnabled = false
        m.addItem(limItem)
        for d in [-5, -1, 1, 5] {
            let it = NSMenuItem(title: (d > 0 ? "Subir " : "Bajar ") + "\(abs(d)) °C  →  \(c.maxTemp + d) °C", action: #selector(changeLimit(_:)), keyEquivalent: "")
            it.target = self
            it.tag = d
            m.addItem(it)
        }
        let profiles = NSMenuItem(title: "Perfiles", action: nil, keyEquivalent: "")
        let pm = NSMenu()
        for (name, mx) in [("Enfriar (30/28)", 30), ("Normal (35/33)", 35), ("Suave (38/36)", 38), ("Amplio (40/38)", 40)] {
            let it = NSMenuItem(title: name, action: #selector(applyProfile(_:)), keyEquivalent: "")
            it.target = self
            it.tag = mx
            pm.addItem(it)
        }
        profiles.submenu = pm
        m.addItem(profiles)
        m.addItem(.separator())

        let tog = NSMenuItem(title: "Protección térmica activada", action: #selector(toggleEnabled), keyEquivalent: "")
        tog.target = self
        tog.state = c.enabled == 1 ? .on : .off
        m.addItem(tog)
        let notif = NSMenuItem(title: "Notificaciones", action: #selector(toggleNotify), keyEquivalent: "")
        notif.target = self
        notif.state = c.notify == 1 ? .on : .off
        m.addItem(notif)
        m.addItem(.separator())

        let pause = NSMenuItem(title: "Pausar carga ahora", action: #selector(pauseCharging), keyEquivalent: "")
        pause.target = self
        m.addItem(pause)
        let resume = NSMenuItem(title: "Reanudar carga", action: #selector(resumeCharging), keyEquivalent: "")
        resume.target = self
        m.addItem(resume)

        let climit = NSMenuItem(title: "Límite de carga: \(c.chargeLimit) % (actual \(currentChargeVal()) %)", action: nil, keyEquivalent: "")
        climit.isEnabled = false
        m.addItem(climit)
        let clm = NSMenu()
        for lvl in [60, 70, 80, 90, 100] {
            let it = NSMenuItem(title: "\(lvl) %", action: #selector(setChargeLimit(_:)), keyEquivalent: "")
            it.target = self
            it.tag = lvl
            it.state = c.chargeLimit == lvl ? .on : .off
            clm.addItem(it)
        }
        let clItem = NSMenuItem(title: "Cambiar límite de carga", action: nil, keyEquivalent: "")
        clItem.submenu = clm
        m.addItem(clItem)
        m.addItem(.separator())

        let events = NSMenuItem(title: "Últimos eventos", action: nil, keyEquivalent: "")
        let em = NSMenu()
        let lines = ((try? String(contentsOfFile: logPath, encoding: .utf8)) ?? "").split(separator: "\n").suffix(8)
        if lines.isEmpty {
            em.addItem(disabled("(sin eventos)"))
        } else {
            for l in lines { em.addItem(disabled(String(l))) }
        }
        events.submenu = em
        m.addItem(events)

        let openLog = NSMenuItem(title: "Abrir registro completo", action: #selector(showLog), keyEquivalent: "")
        openLog.target = self
        m.addItem(openLog)
        let copy = NSMenuItem(title: "Copiar estado al portapapeles", action: #selector(copyStatus), keyEquivalent: "")
        copy.target = self
        m.addItem(copy)
        let restart = NSMenuItem(title: "Reiniciar AlDente", action: #selector(restartAldenteAction), keyEquivalent: "")
        restart.target = self
        m.addItem(restart)
        m.addItem(.separator())

        let quit = NSMenuItem(title: "Salir", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        m.addItem(quit)
        return m
    }

    func disabled(_ s: String) -> NSMenuItem {
        let it = NSMenuItem(title: s, action: nil, keyEquivalent: "")
        it.isEnabled = false
        return it
    }

    func writeConfig(_ mutate: (inout Conf) -> Void) {
        var c = readConf()
        mutate(&c)
        c.maxTemp = min(60, max(20, c.maxTemp))
        c.resumeTemp = max(20, min(c.maxTemp - 1, c.resumeTemp < c.maxTemp ? c.resumeTemp : c.maxTemp - 2))
        writeConf(c)
        refresh()
    }

    @objc func changeLimit(_ sender: NSMenuItem) {
        writeConfig { $0.maxTemp += sender.tag; $0.resumeTemp = $0.maxTemp - 2 }
    }

    @objc func applyProfile(_ sender: NSMenuItem) {
        writeConfig { $0.maxTemp = sender.tag; $0.resumeTemp = sender.tag - 2 }
    }

    @objc func toggleEnabled() {
        writeConfig { $0.enabled = ($0.enabled == 1) ? 0 : 1 }
    }

    @objc func toggleNotify() {
        writeConfig { $0.notify = ($0.notify == 1) ? 0 : 1 }
    }

    @objc func setChargeLimit(_ sender: NSMenuItem) {
        writeConfig { $0.chargeLimit = sender.tag }
        setChargeVal(sender.tag)
        restartAldente()
        refresh()
    }

    @objc func pauseCharging() {
        let c = readConf()
        setChargeVal(5)
        restartAldente()
        try? "cooling".write(toFile: statePath, atomically: true, encoding: .utf8)
        _ = c
        refresh()
    }

    @objc func resumeCharging() {
        let c = readConf()
        setChargeVal(c.chargeLimit)
        restartAldente()
        try? "normal".write(toFile: statePath, atomically: true, encoding: .utf8)
        refresh()
    }

    @objc func restartAldenteAction() {
        restartAldente()
        refresh()
    }

    @objc func showLog() {
        NSWorkspace.shared.open(URL(fileURLWithPath: logPath))
    }

    @objc func copyStatus() {
        let b = lastBattery
        let c = readConf()
        let s = "Batería \(b.soc) % · \(String(format: "%.1f", b.temp)) °C · \(fmtWatts(b)) · \(stateText(b)) · límite térmico \(c.maxTemp)°/\(c.resumeTemp)° · límite carga \(c.chargeLimit) %"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
    }

    @objc func quit() { NSApp.terminate(nil) }
}

// Modo diagnóstico: --dump imprime las líneas del menú por consola
if CommandLine.arguments.contains("--dump") {
    let b = readBattery()
    let c = readConf()
    print("Batería: \(b.soc) % · \(String(format: "%.1f", b.temp)) °C · \(String(format: "%+.1f W", b.voltageMV * b.amperageMA / 1_000_000.0))")
    print("Estado: cargando=\(b.charging) enchufado=\(b.plugged) adaptador=\(b.plugged ? b.adapterWatts : 0)W")
    print("Salud: \(String(format: "%.0f", Double(b.maxCap) / Double(max(1, b.designCap)) * 100)) % (\(b.maxCap)/\(b.designCap) mAh) · \(b.cycles) ciclos")
    print("Límite térmico: \(c.maxTemp)/\(c.resumeTemp) °C · protección=\(c.enabled) · notif=\(c.notify) · límite carga=\(c.chargeLimit) %")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
