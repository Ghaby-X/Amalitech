#!/usr/bin/env python3
"""TechStream web server - a deliberately "buggy" service for the self-healing lab.

Endpoints (port 8080):
  GET /health        always 200, so the load balancer keeps the instance in
                     service even while it is broken - the error-rate alarm,
                     not the health check, has to catch the fault
  GET /api/orders    the "business" endpoint: JSON after 20-80 ms of work
  GET /              small HTML page naming the instance

Chaos switches (only from the instance itself, 127.0.0.1):
  POST /chaos/errors?rate=0.5   answer that share of /api/orders with HTTP 500
  POST /chaos/cpu?workers=2     burn CPU in child processes (one per vCPU)
  POST /chaos/latency?ms=800    add delay to /api/orders
  POST /chaos/reset             clear everything

The faults live only in this process's memory: restarting the service heals
it. That is the bug the automated remediation fixes.
Every request is logged as one JSON line to stdout (journald) and to
/var/log/techstream/access.log (shipped to CloudWatch Logs).
"""

from __future__ import annotations

import json
import multiprocessing
import os
import random
import socket
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

PORT = int(os.environ.get("PORT", "8080"))
LOG_PATH = os.environ.get("ACCESS_LOG", "/var/log/techstream/access.log")
HOSTNAME = socket.gethostname()


class Chaos:
    def __init__(self) -> None:
        self.lock = threading.Lock()
        self.error_rate = 0.0
        self.extra_latency_ms = 0
        # Processes, not threads: Python threads share one interpreter lock and
        # could only ever load one vCPU.
        self.cpu_workers: list[multiprocessing.Process] = []

    def state(self) -> dict:
        return {
            "error_rate": self.error_rate,
            "extra_latency_ms": self.extra_latency_ms,
            "cpu_workers": sum(p.is_alive() for p in self.cpu_workers),
        }

    def burn_cpu(self, workers: int) -> None:
        with self.lock:
            for _ in range(workers):
                # "spawn" behaves the same on every Python version (3.14
                # changed the Linux default to forkserver).
                p = multiprocessing.get_context("spawn").Process(target=spin, daemon=True)
                p.start()
                self.cpu_workers.append(p)

    def reset(self) -> None:
        with self.lock:
            self.error_rate = 0.0
            self.extra_latency_ms = 0
            for p in self.cpu_workers:
                p.terminate()
            self.cpu_workers = []


def spin() -> None:
    x = 0
    while True:
        x = (x * 31 + 7) % 1_000_003


chaos = Chaos()
log_lock = threading.Lock()
os.makedirs(os.path.dirname(LOG_PATH), exist_ok=True)


def log(entry: dict) -> None:
    line = json.dumps(entry, separators=(",", ":"))
    print(line, flush=True)
    with log_lock, open(LOG_PATH, "a") as f:
        f.write(line + "\n")


class Handler(BaseHTTPRequestHandler):
    server_version = "TechStream/1.0"
    protocol_version = "HTTP/1.1"

    def log_message(self, *_args) -> None:  # replaced by JSON logging
        pass

    def send(self, status: int, body: dict | str, content_type: str = "application/json") -> None:
        data = (json.dumps(body) if isinstance(body, dict) else body).encode()
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)
        self.status = status

    def handle_one(self, method: str) -> None:
        start = time.monotonic()
        url = urlparse(self.path)
        self.status = 0
        try:
            if method == "POST" and url.path.startswith("/chaos/"):
                self.chaos(url)
            elif method == "GET" and url.path == "/health":
                self.send(200, {"status": "ok"})
            elif method == "GET" and url.path == "/api/orders":
                self.orders()
            elif method == "GET" and url.path == "/":
                self.send(200, f"<h1>TechStream</h1><p>Served by {HOSTNAME}</p>", "text/html")
            else:
                self.send(404, {"error": "not found"})
        finally:
            log({
                "ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                "host": HOSTNAME,
                "method": method,
                "path": url.path,
                "status": self.status,
                "latency_ms": round((time.monotonic() - start) * 1000, 1),
                "chaos": chaos.state(),
            })

    def orders(self) -> None:
        time.sleep(random.uniform(0.02, 0.08) + chaos.extra_latency_ms / 1000)
        if random.random() < chaos.error_rate:
            self.send(500, {"error": "order service failed", "host": HOSTNAME})
            return
        self.send(200, {
            "host": HOSTNAME,
            "orders": [{"id": random.randint(1000, 9999), "total": round(random.uniform(5, 500), 2)}
                       for _ in range(3)],
        })

    def chaos(self, url) -> None:
        if self.client_address[0] != "127.0.0.1":
            self.send(403, {"error": "chaos switches are local only"})
            return
        q = {k: v[0] for k, v in parse_qs(url.query).items()}
        action = url.path.removeprefix("/chaos/")
        if action == "errors":
            chaos.error_rate = min(max(float(q.get("rate", "0.5")), 0.0), 1.0)
        elif action == "cpu":
            chaos.burn_cpu(int(q.get("workers", "2")))
        elif action == "latency":
            chaos.extra_latency_ms = int(q.get("ms", "800"))
        elif action == "reset":
            chaos.reset()
        else:
            self.send(404, {"error": f"unknown chaos action {action}"})
            return
        self.send(200, {"chaos": chaos.state()})

    def do_GET(self) -> None:
        self.handle_one("GET")

    def do_POST(self) -> None:
        self.handle_one("POST")


if __name__ == "__main__":
    log({"event": "start", "host": HOSTNAME, "port": PORT})
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
