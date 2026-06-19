#!/usr/bin/env python3
"""Small HTTP health service for the Linux infrastructure mini lab."""

from __future__ import annotations

import json
import logging
import os
import socket
import sys
import time
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any


SERVICE_NAME = "infra-demo"
START_TIME = time.time()


def env_int(name: str, default: int) -> int:
    value = os.getenv(name, str(default))
    try:
        return int(value)
    except ValueError:
        raise SystemExit(f"{name} must be an integer, got {value!r}")


def now_utc() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def build_logger() -> logging.Logger:
    logger = logging.getLogger(SERVICE_NAME)
    logger.setLevel(logging.INFO)
    logger.handlers.clear()

    formatter = logging.Formatter(
        "%(asctime)s %(levelname)s %(name)s %(message)s",
        datefmt="%Y-%m-%dT%H:%M:%S%z",
    )

    stream_handler = logging.StreamHandler(sys.stdout)
    stream_handler.setFormatter(formatter)
    logger.addHandler(stream_handler)

    log_path = os.getenv("INFRA_DEMO_LOG_PATH")
    if log_path:
        path = Path(log_path)
        path.parent.mkdir(parents=True, exist_ok=True)
        file_handler = logging.FileHandler(path)
        file_handler.setFormatter(formatter)
        logger.addHandler(file_handler)

    return logger


LOGGER = build_logger()


def state_snapshot() -> dict[str, Any]:
    state_dir = Path(os.getenv("INFRA_DEMO_STATE_DIR", "/var/lib/infra-demo"))
    snapshot = state_dir / "health-snapshot.json"
    if not snapshot.exists():
        return {"maintenance_snapshot": "not-yet-created"}

    try:
        return json.loads(snapshot.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        return {"maintenance_snapshot": "unreadable", "error": str(exc)}


def health_payload() -> dict[str, Any]:
    uptime_seconds = int(time.time() - START_TIME)
    return {
        "status": "ok",
        "service": SERVICE_NAME,
        "version": os.getenv("INFRA_DEMO_VERSION", "dev"),
        "hostname": socket.gethostname(),
        "time_utc": now_utc(),
        "uptime_seconds": uptime_seconds,
        "maintenance": state_snapshot(),
    }


class Handler(BaseHTTPRequestHandler):
    server_version = "InfraDemoHTTP/1.0"

    def log_message(self, fmt: str, *args: Any) -> None:
        LOGGER.info("%s %s", self.address_string(), fmt % args)

    def send_json(self, payload: dict[str, Any], status: int = 200) -> None:
        body = json.dumps(payload, indent=2, sort_keys=True).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def send_text(self, body: str, status: int = 200) -> None:
        encoded = body.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(encoded)))
        self.end_headers()
        self.wfile.write(encoded)

    def do_GET(self) -> None:  # noqa: N802 - required by BaseHTTPRequestHandler
        if self.path in {"/health", "/ready"}:
            self.send_json(health_payload())
            return

        if self.path == "/metrics":
            uptime_seconds = int(time.time() - START_TIME)
            self.send_text(
                "\n".join(
                    [
                        "# HELP infra_demo_up Whether the infra-demo service is up.",
                        "# TYPE infra_demo_up gauge",
                        "infra_demo_up 1",
                        "# HELP infra_demo_uptime_seconds Process uptime in seconds.",
                        "# TYPE infra_demo_uptime_seconds counter",
                        f"infra_demo_uptime_seconds {uptime_seconds}",
                        "",
                    ]
                )
            )
            return

        if self.path == "/":
            self.send_text("infra-demo is running. See /health.\n")
            return

        self.send_json({"status": "not_found", "path": self.path}, status=404)


def main() -> None:
    bind = os.getenv("INFRA_DEMO_BIND", "127.0.0.1")
    port = env_int("INFRA_DEMO_PORT", 8080)
    server = ThreadingHTTPServer((bind, port), Handler)
    LOGGER.info("starting %s on %s:%s", SERVICE_NAME, bind, port)

    try:
        server.serve_forever(poll_interval=0.5)
    except KeyboardInterrupt:
        LOGGER.info("received keyboard interrupt")
    finally:
        server.server_close()
        LOGGER.info("stopped %s", SERVICE_NAME)


if __name__ == "__main__":
    main()

