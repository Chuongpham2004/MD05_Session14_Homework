"""Nhan webhook va in moi thong bao tren mot dong (thay cho Slack/Telegram)."""
import json
from datetime import datetime
from http.server import BaseHTTPRequestHandler, HTTPServer


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        alerts = ", ".join(
            f'{a["labels"].get("alertname")}={a["status"]}' for a in body.get("alerts", [])
        )
        # Duong dan (/alertmanager hoac /grafana) cho biet ben nao da gui
        print(f"{datetime.now():%H:%M:%S} {self.path[1:]:<12} {alerts}", flush=True)
        self.send_response(200)
        self.end_headers()

    def log_message(self, *args):
        pass


HTTPServer(("", 8080), Handler).serve_forever()
