"""hello-nkp: the reference demo app.

A deliberately small FastAPI service. Its only job is to make the delivery
pipeline *visible*: the page shows which version (git SHA) is running in which
environment, so every commit -> gate -> GitOps -> promotion step can be watched
live during a demo. Copy this app as the starting point for new demos.
"""

from __future__ import annotations

import html
import os
import socket
from datetime import UTC, datetime

from fastapi import FastAPI
from fastapi.responses import HTMLResponse

APP_NAME = os.getenv("APP_NAME", "hello-nkp")
APP_VERSION = os.getenv("APP_VERSION", "dev")
ENVIRONMENT = os.getenv("ENVIRONMENT", "local")
MESSAGE = os.getenv("MESSAGE", "Hello from Nutanix Kubernetes Platform!")

# One color per environment makes promotions obvious on screen.
ENV_COLORS = {
    "local": "#7855FA",  # Nutanix iris
    "dev": "#1FDDE9",
    "staging": "#F7B500",
    "prod": "#3ECF8E",
}

STARTED_AT = datetime.now(UTC)

app = FastAPI(title=APP_NAME, version=APP_VERSION)


def info() -> dict[str, str]:
    return {
        "app": APP_NAME,
        "version": APP_VERSION,
        "environment": ENVIRONMENT,
        "message": MESSAGE,
        "pod": os.getenv("POD_NAME") or socket.gethostname(),
        "started_at": STARTED_AT.isoformat(timespec="seconds"),
    }


@app.get("/healthz")
def healthz() -> dict[str, str]:
    """Liveness: the process is up."""
    return {"status": "ok"}


@app.get("/readyz")
def readyz() -> dict[str, str]:
    """Readiness: ready to receive traffic (add dependency checks here)."""
    return {"status": "ready"}


@app.get("/api/info")
def api_info() -> dict[str, str]:
    return info()


@app.get("/", response_class=HTMLResponse)
def index() -> str:
    data = {k: html.escape(v) for k, v in info().items()}
    color = ENV_COLORS.get(ENVIRONMENT, "#7855FA")
    rows = "".join(f"<tr><th>{k}</th><td>{v}</td></tr>" for k, v in data.items() if k != "message")
    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{data["app"]} · {data["environment"]}</title>
  <style>
    body {{ margin: 0; font-family: system-ui, sans-serif; background: #131313; color: #f5f5f5; }}
    .band {{ background: {color}; color: #131313; padding: 1rem 2rem; font-weight: 700;
             letter-spacing: .08em; text-transform: uppercase; }}
    main {{ padding: 3rem 2rem; max-width: 46rem; }}
    h1 {{ font-size: 2.4rem; margin: 0 0 2rem; }}
    table {{ border-collapse: collapse; width: 100%; }}
    th, td {{ text-align: left; padding: .55rem .8rem; border-bottom: 1px solid #333; }}
    th {{ color: #a9a9a9; font-weight: 500; width: 9rem; }}
    footer {{ padding: 0 2rem; color: #777; font-size: .85rem; }}
  </style>
</head>
<body>
  <div class="band">{data["environment"]} environment</div>
  <main>
    <h1>{data["message"]}</h1>
    <table>{rows}</table>
  </main>
  <footer>Delivered by the nutanix-coral-demos DevSecOps pipeline · GitOps on NKP</footer>
</body>
</html>"""
