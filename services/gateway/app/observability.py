"""Prometheus metrics shared by every service: request count and latency."""

import time

from prometheus_client import Counter, Histogram, make_asgi_app
from starlette.middleware.base import BaseHTTPMiddleware

REQUESTS = Counter(
    "http_requests_total",
    "Total HTTP requests",
    ["service", "method", "path", "status"],
)
LATENCY = Histogram(
    "http_request_duration_seconds",
    "HTTP request latency in seconds",
    ["service", "method", "path"],
)


class MetricsMiddleware(BaseHTTPMiddleware):
    def __init__(self, app, service_name: str):
        super().__init__(app)
        self.service_name = service_name

    async def dispatch(self, request, call_next):
        start = time.perf_counter()
        response = await call_next(request)
        # Use the route template (/orders/{order_id}), not the raw URL,
        # so that Prometheus does not get one time series per order id.
        route = request.scope.get("route")
        path = getattr(route, "path", "unmatched")
        if path != "/metrics":
            LATENCY.labels(self.service_name, request.method, path).observe(
                time.perf_counter() - start
            )
            REQUESTS.labels(
                self.service_name, request.method, path, str(response.status_code)
            ).inc()
        return response


def setup_observability(app, service_name: str) -> None:
    app.add_middleware(MetricsMiddleware, service_name=service_name)
    app.mount("/metrics", make_asgi_app())
