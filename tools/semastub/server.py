#!/usr/bin/env python3
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

API_KEY = os.environ.get("SEMASTUB_API_KEY", "sema-api-key")
COOKIE = "X-Session"
USER_HEADER = "X-User"
SESSIONS = {}
LOGS = []


def cookie_value(handler):
    raw = handler.headers.get("Cookie", "")
    for part in raw.split(";"):
        name, _, value = part.strip().partition("=")
        if name == COOKIE:
            return value
    return ""


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def reply(self, status, headers=None, body=b""):
        self.send_response(status)
        for name, value in (headers or {}).items():
            self.send_header(name, value)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)

    def record(self):
        LOGS.append({
            "path": self.path,
            "method": self.command,
            "cookie": self.headers.get("Cookie", ""),
            "api_key": self.headers.get("X-Api-Key", ""),
            "user": self.headers.get(USER_HEADER, ""),
        })

    def authorized(self):
        return self.headers.get("X-Api-Key", "") == API_KEY

    def do_GET(self):
        self.record()
        if self.path == "/_log":
            self.reply(200, {"Content-Type": "application/json"}, json.dumps(LOGS).encode())
            return
        if self.path == "/_echo":
            self.reply(200, {"Content-Type": "application/json"}, json.dumps(dict(self.headers)).encode())
            return
        if not self.authorized():
            self.reply(401)
            return

        path = self.path.split("?", 1)[0]
        token = cookie_value(self)
        if path == "/verify":
            if token in SESSIONS:
                user = SESSIONS[token]
                self.reply(200, {
                    "Set-Cookie": f"{COOKIE}={token}; Path=/; HttpOnly",
                    USER_HEADER: user,
                })
            elif token == "renew":
                self.reply(200, {
                    "Set-Cookie": f"{COOKIE}=renewed; Path=/; HttpOnly",
                    USER_HEADER: "testuser",
                })
            elif token == "expired":
                self.reply(401, {"Set-Cookie": f"{COOKIE}=; Path=/; Max-Age=0; HttpOnly"})
            else:
                self.reply(403, {"Set-Cookie": f"{COOKIE}=; Path=/; Max-Age=0; HttpOnly"})
            return
        if path == "/create":
            user = self.headers.get(USER_HEADER, "")
            if not user:
                self.reply(400)
                return
            token = "sess-" + user
            SESSIONS[token] = user
            self.reply(200, {
                "Set-Cookie": f"{COOKIE}={token}; Path=/; HttpOnly",
                USER_HEADER: user,
            })
            return
        if path == "/forget":
            SESSIONS.pop(token, None)
            self.reply(204, {"Set-Cookie": f"{COOKIE}=; Path=/; Max-Age=0; HttpOnly"})
            return
        self.reply(404)


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8898), Handler).serve_forever()
