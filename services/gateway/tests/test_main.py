import httpx
from fastapi.testclient import TestClient

import app.main as gateway


def fake_backends(request: httpx.Request) -> httpx.Response:
    path = request.url.path
    if path == "/products":
        return httpx.Response(200, json=[{"id": 1, "name": "Keyboard", "price": 89.0}])
    if path == "/products/1":
        return httpx.Response(200, json={"id": 1, "name": "Keyboard", "price": 89.0})
    if path.startswith("/products/"):
        return httpx.Response(404, json={"detail": "Product not found"})
    if path == "/orders" and request.method == "POST":
        return httpx.Response(201, json={"id": 7, "product_id": 1, "quantity": 2})
    return httpx.Response(404, json={"detail": "not found"})


gateway.transport = httpx.MockTransport(fake_backends)
client = TestClient(gateway.app)


def test_health():
    assert client.get("/health").json()["service"] == "gateway"


def test_products_are_forwarded():
    response = client.get("/api/products")
    assert response.status_code == 200
    assert response.json()[0]["name"] == "Keyboard"


def test_order_for_known_product():
    response = client.post("/api/orders", json={"product_id": 1, "quantity": 2})
    assert response.status_code == 201
    assert response.json()["id"] == 7


def test_order_for_unknown_product_is_refused():
    response = client.post("/api/orders", json={"product_id": 42, "quantity": 1})
    assert response.status_code == 400


def test_backend_down_returns_502():
    def broken(request):
        raise httpx.ConnectError("connection refused")

    gateway.transport = httpx.MockTransport(broken)
    try:
        assert client.get("/api/products").status_code == 502
    finally:
        gateway.transport = httpx.MockTransport(fake_backends)
