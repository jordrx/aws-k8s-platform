"""Gateway: the single public entry point. Forwards calls to catalog and orders."""

import os

import httpx
from fastapi import FastAPI, HTTPException
from fastapi.responses import JSONResponse

from app.observability import setup_observability

SERVICE = "gateway"
CATALOG_URL = os.getenv("CATALOG_URL", "http://localhost:8001")
ORDERS_URL = os.getenv("ORDERS_URL", "http://localhost:8002")

# Tests replace this with httpx.MockTransport, so no real service is needed.
transport: httpx.AsyncBaseTransport | None = None

app = FastAPI(title="gateway")
setup_observability(app, SERVICE)


async def forward(name: str, base_url: str, method: str, path: str, body=None) -> httpx.Response:
    async with httpx.AsyncClient(base_url=base_url, timeout=5.0, transport=transport) as client:
        try:
            return await client.request(method, path, json=body)
        except httpx.HTTPError as exc:
            raise HTTPException(status_code=502, detail=f"{name} unavailable") from exc


def relay(response: httpx.Response) -> JSONResponse:
    return JSONResponse(status_code=response.status_code, content=response.json())


@app.get("/health")
def health() -> dict:
    return {"status": "ok", "service": SERVICE}


@app.get("/api/products")
async def list_products():
    return relay(await forward("catalog", CATALOG_URL, "GET", "/products"))


@app.get("/api/products/{product_id}")
async def get_product(product_id: int):
    return relay(await forward("catalog", CATALOG_URL, "GET", f"/products/{product_id}"))


@app.get("/api/orders")
async def list_orders():
    return relay(await forward("orders", ORDERS_URL, "GET", "/orders"))


@app.post("/api/orders")
async def create_order(order: dict):
    # Refuse an order for a product that does not exist.
    product = await forward("catalog", CATALOG_URL, "GET", f"/products/{order.get('product_id')}")
    if product.status_code == 404:
        raise HTTPException(status_code=400, detail="Unknown product")
    return relay(await forward("orders", ORDERS_URL, "POST", "/orders", body=order))
