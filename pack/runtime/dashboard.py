#!/usr/bin/env python3
"""Panel local de solo loopback para Brain Mini (sin Gen10)."""
import argparse
import hmac
import json
import re
import secrets
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

import client
import store

BASE = Path(__file__).resolve().parent
ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,95}$")


def safe_id(value):
    if not isinstance(value, str) or not ID_RE.fullmatch(value):
        raise ValueError("Invalid identifier")
    return value


def local_status():
    return client.status_snapshot()


def local_decision(ident, choice, evidence):
    safe_id(ident)
    if choice == "night":
        return store.decide(ident, "night", evidence)
    return store.decide(ident, choice, evidence)


def make_handler(port, approve=False):
    host = f"127.0.0.1:{port}"
    origin = f"http://{host}"
    token = secrets.token_urlsafe(32)
    page = (BASE / "dashboard.html").read_text(encoding="utf-8").replace("__CSRF__", token).replace("__APPROVE__", "true" if approve else "false")

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_):
            pass

        def reply(self, status, data, kind="application/json; charset=utf-8"):
            body = json.dumps(data, ensure_ascii=False).encode("utf-8") if kind.startswith("application/json") else data.encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("X-Frame-Options", "DENY")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("Content-Security-Policy", "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'")
            self.end_headers()
            self.wfile.write(body)

        def allowed_host(self):
            if self.headers.get("Host") != host or self.headers.get("Sec-Fetch-Site") == "cross-site":
                self.reply(403, {"error": "Solo localhost"})
                return False
            return True

        def do_GET(self):
            if not self.allowed_host():
                return
            path = urlsplit(self.path).path
            if path == "/":
                return self.reply(200, page, "text/html; charset=utf-8")
            try:
                if path == "/api/status":
                    return self.reply(200, local_status())
                pieces = path.split("/")
                if len(pieces) == 4 and pieces[1:3] == ["api", "job"]:
                    ident = safe_id(pieces[3])
                    return self.reply(200, {"job": store.show(ident), "events": store.events(ident)})
                return self.reply(404, {"error": "Ruta desconocida"})
            except Exception:
                return self.reply(502, {"error": "No se pudo consultar el controlador local."})

        def do_POST(self):
            if not self.allowed_host():
                return
            if not approve or self.headers.get("Origin") != origin or not hmac.compare_digest(self.headers.get("X-Brain-CSRF", ""), token):
                return self.reply(403, {"error": "Operación no autorizada"})
            if self.path != "/api/decision" or self.headers.get("Content-Type") != "application/json":
                return self.reply(404, {"error": "Ruta desconocida"})
            try:
                length = int(self.headers.get("Content-Length", 0))
                if not 0 < length <= 2048:
                    raise ValueError("Solicitud inválida")
                data = json.loads(self.rfile.read(length))
                ident = safe_id(data["id"])
                choice = data["decision"]
                if choice not in ("now", "queue", "night", "chat", "decline"):
                    raise ValueError("Decisión inválida")
                if data.get("confirmed") is not True:
                    raise ValueError("Confirma la decisión explícitamente")
                evidence = "Usuario: confirmación explícita desde panel local Brain Mini (" + choice + ")"
                return self.reply(200, local_decision(ident, choice, evidence))
            except (ValueError, KeyError, TypeError) as exc:
                return self.reply(400, {"error": str(exc) or "Solicitud inválida"})
            except Exception:
                return self.reply(409, {"error": "Decisión no aplicada."})

    return Handler


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=17654)
    parser.add_argument("--approve", action="store_true")
    args = parser.parse_args()
    if not 1024 <= args.port <= 65535:
        parser.error("Puerto 1024..65535")
    with ThreadingHTTPServer(("127.0.0.1", args.port), make_handler(args.port, approve=args.approve)) as server:
        print(f"Brain Mini: http://127.0.0.1:{args.port} ({'decisiones' if args.approve else 'solo lectura'})", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
