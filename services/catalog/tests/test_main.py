from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_health():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json()["service"] == "catalog"


def test_list_products():
    response = client.get("/products")
    assert response.status_code == 200
    assert len(response.json()) == 3


def test_get_unknown_product_returns_404():
    assert client.get("/products/999").status_code == 404


def test_metrics_exposed():
    client.get("/products")
    body = client.get("/metrics").text
    assert "http_requests_total" in body
