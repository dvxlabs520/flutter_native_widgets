#!/usr/bin/env python3
"""Servidor local de ejemplo para el pedido de librería (DATOS DE EJEMPLO).

Control externo para QA/desarrollo del ejemplo `order` de flutter_native_widgets.

Endpoints:
  GET  /order   -> 200 {"version": N, "lines": [{"id","title","quantity"}...]}
  POST /order   -> reemplaza las líneas; body JSON {"lines": [...]} (los ids
                   ausentes se generan; quantity entero 1..99; "prepared"
                   opcional entero 0..quantity — progreso remoto autoritativo
                   para esa línea, ver example/order/README.md). Incrementa la
                   versión y responde el nuevo estado completo.
  GET  /version -> 200 {"version": N} (sondeo ligero)
  GET  /state   -> igual que /order (alias explícito de evidencia)

Estado persistente en el archivo `order_state.json` junto a este script:
también puede editarse a mano con el servidor parado y reiniciar.

Acceso desde un teléfono físico en la misma LAN (solo desarrollo): arranca
con host 0.0.0.0 y usa la IP del Mac en el dispositivo:
  python3 order_server.py 8737 0.0.0.0
(0.0.0.0 expone el servidor a toda la red local; no usar fuera de una LAN de
confianza, es un servidor de demostración sin autenticación.)

Uso:  python3 example/order/server/order_server.py [puerto] [host]
      por defecto puerto 8737 y host 127.0.0.1 (solo esta máquina)
"""
import json
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

STATE_FILE = Path(__file__).with_name("order_state.json")

INITIAL = {
    "version": 1,
    "lines": [
        {"id": "l1", "title": "El nombre de la rosa (ejemplo)", "quantity": 2},
        {"id": "l2", "title": "Cien años de soledad (ejemplo)", "quantity": 1},
        {"id": "l3", "title": "La sombra del viento (ejemplo)", "quantity": 3},
    ],
}


def load():
    if STATE_FILE.exists():
        return json.loads(STATE_FILE.read_text())
    return json.loads(json.dumps(INITIAL))


def save(state):
    STATE_FILE.write_text(json.dumps(state, indent=2, ensure_ascii=False) + "\n")


class Handler(BaseHTTPRequestHandler):
    def _json(self, code, payload):
        body = (json.dumps(payload, ensure_ascii=False) + "\n").encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, fmt, *args):
        sys.stderr.write("order_server: " + fmt % args + "\n")

    def do_GET(self):
        state = load()
        if self.path in ("/order", "/state"):
            self._json(200, state)
        elif self.path == "/version":
            self._json(200, {"version": state["version"]})
        else:
            self._json(404, {"error": "not found"})

    def do_POST(self):
        if self.path != "/order":
            self._json(404, {"error": "not found"})
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
            payload = json.loads(self.rfile.read(length) or b"{}")
            lines = payload["lines"]
            assert isinstance(lines, list) and lines, "lines debe ser una lista no vacía"
            for i, line in enumerate(lines):
                assert 0 < int(line["quantity"]) < 100, "quantity entero 1..99"
                line["quantity"] = int(line["quantity"])
                line.setdefault("id", "l%d" % (i + 1))
                assert line.get("title"), "title requerido"
                if "prepared" in line:
                    # progreso remoto opcional: entero dentro de [0, quantity]
                    assert 0 <= int(line["prepared"]) <= line["quantity"], \
                        "prepared entero 0..quantity"
                    line["prepared"] = int(line["prepared"])
        except (ValueError, KeyError, AssertionError, TypeError) as exc:
            self._json(400, {"error": str(exc)})
            return
        state = load()
        state = {"version": state["version"] + 1, "lines": lines}
        save(state)
        self._json(200, state)


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8737
    host = sys.argv[2] if len(sys.argv) > 2 else "127.0.0.1"
    if not STATE_FILE.exists():
        save(load())
    print(f"servidor de pedido de ejemplo en http://{host}:{port} (state: {STATE_FILE})")
    HTTPServer((host, port), Handler).serve_forever()
