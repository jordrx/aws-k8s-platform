from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_health_and_ready():
    assert client.get("/health").status_code == 200
    assert client.get("/ready").json() == {"status": "ready"}


def test_create_then_read_order():
    created = client.post("/orders", json={"product_id": 1, "quantity": 2})
    assert created.status_code == 201
    order_id = created.json()["id"]
    assert client.get(f"/orders/{order_id}").json()["quantity"] == 2


def test_invalid_quantity_rejected():
    response = client.post("/orders", json={"product_id": 1, "quantity": 0})
    assert response.status_code == 422


def test_unknown_order_returns_404():
    assert client.get("/orders/999999").status_code == 404
