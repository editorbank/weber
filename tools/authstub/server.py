#!/usr/bin/env python3
import base64
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

USER = os.environ.get("AUTHSTUB_USER", "admin")
PASS = os.environ.get("AUTHSTUB_PASS", "admin")
LOGS = []


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def record(self):
        LOGS.append({
            "path": self.path,
            "method": self.command,
            "authorization": self.headers.get("Authorization", ""),
        })

    def do_GET(self):
        self.record()
        if self.path == "/_log":
            body = json.dumps(LOGS).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path.rstrip("/") != "/basic":
            self.send_response(404)
            self.end_headers()
            return
        auth = self.headers.get("Authorization", "")
        ok = False
        if auth.startswith("Basic "):
            try:
                decoded = base64.b64decode(auth[6:]).decode("utf-8")
                login, _, password = decoded.partition(":")
                ok = login == USER and password == PASS
            except Exception:
                ok = False
        self.send_response(200 if ok else 401)
        self.end_headers()


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8899), Handler).serve_forever()
