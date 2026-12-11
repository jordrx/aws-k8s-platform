"""Catalog service: read-only list of products."""

from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

from app.observability import setup_observability

SERVICE = "catalog"

app = FastAPI(title="catalog")
setup_observability(app, SERVICE)


class Product(BaseModel):
    id: int
    name: str
    price: float


PRODUCTS: dict[int, Product] = {
    1: Product(id=1, name="Mechanical keyboard", price=89.0),
    2: Product(id=2, name="USB-C dock", price=129.0),
    3: Product(id=3, name="27-inch monitor", price=249.0),
}


@app.get("/health")
def health() -> dict:
    return {"status": "ok", "service": SERVICE}


@app.get("/products")
def list_products() -> list[Product]:
    return list(PRODUCTS.values())


@app.get("/products/{product_id}")
def get_product(product_id: int) -> Product:
    product = PRODUCTS.get(product_id)
    if product is None:
        raise HTTPException(status_code=404, detail="Product not found")
    return product
