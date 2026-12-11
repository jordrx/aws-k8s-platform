"""Orders service: create and read orders. Uses Redis when REDIS_URL is set."""

import itertools
import json
import os

import redis
from fastapi import FastAPI, HTTPException, Response
from pydantic import BaseModel, Field

from app.observability import setup_observability

SERVICE = "orders"


class OrderIn(BaseModel):
    product_id: int = Field(gt=0)
    quantity: int = Field(gt=0, le=100)


class Order(OrderIn):
    id: int


class MemoryStore:
    """Used for local runs and tests: data is lost on restart."""

    def __init__(self):
        self._orders: dict[int, Order] = {}
        self._ids = itertools.count(1)

    def ping(self) -> bool:
        return True

    def add(self, order_in: OrderIn) -> Order:
        order = Order(id=next(self._ids), **order_in.model_dump())
        self._orders[order.id] = order
        return order

    def get(self, order_id: int) -> Order | None:
        return self._orders.get(order_id)

    def all(self) -> list[Order]:
        return list(self._orders.values())


class RedisStore:
    """Used in Kubernetes: orders survive a pod restart."""

    def __init__(self, client: redis.Redis):
        self._r = client

    def ping(self) -> bool:
        try:
            return bool(self._r.ping())
        except redis.RedisError:
            return False

    def add(self, order_in: OrderIn) -> Order:
        order = Order(id=int(self._r.incr("orders:next_id")), **order_in.model_dump())
        self._r.hset("orders", str(order.id), order.model_dump_json())
        return order

    def get(self, order_id: int) -> Order | None:
        raw = self._r.hget("orders", str(order_id))
        return Order(**json.loads(raw)) if raw else None

    def all(self) -> list[Order]:
        return [Order(**json.loads(v)) for v in self._r.hvals("orders")]


def make_store():
    url = os.getenv("REDIS_URL")
    return RedisStore(redis.Redis.from_url(url)) if url else MemoryStore()


store = make_store()
app = FastAPI(title="orders")
setup_observability(app, SERVICE)


@app.get("/health")
def health() -> dict:
    """Liveness: the process answers."""
    return {"status": "ok", "service": SERVICE}


@app.get("/ready")
def ready(response: Response) -> dict:
    """Readiness: the process can reach its storage."""
    if not store.ping():
        response.status_code = 503
        return {"status": "storage unavailable"}
    return {"status": "ready"}


@app.post("/orders", status_code=201)
def create_order(order_in: OrderIn) -> Order:
    return store.add(order_in)


@app.get("/orders")
def list_orders() -> list[Order]:
    return store.all()


@app.get("/orders/{order_id}")
def get_order(order_id: int) -> Order:
    order = store.get(order_id)
    if order is None:
        raise HTTPException(status_code=404, detail="Order not found")
    return order
