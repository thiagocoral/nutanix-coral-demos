from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_healthz() -> None:
    assert client.get("/healthz").json() == {"status": "ok"}


def test_readyz() -> None:
    assert client.get("/readyz").json() == {"status": "ready"}


def test_info_has_delivery_metadata() -> None:
    body = client.get("/api/info").json()
    assert {"app", "version", "environment", "message", "pod"} <= body.keys()


def test_index_renders_and_escapes() -> None:
    resp = client.get("/")
    assert resp.status_code == 200
    assert "<h1>" in resp.text
    assert "<script>" not in resp.text
