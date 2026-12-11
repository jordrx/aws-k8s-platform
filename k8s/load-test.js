// k6 load test: 50 virtual users call the gateway for 2 minutes.
// Run it, then watch the autoscaler in another terminal: kubectl get hpa gateway -w
import http from "k6/http";
import { check, sleep } from "k6";

const BASE_URL = __ENV.BASE_URL || "http://localhost:8080";

export default function () {
  const res = http.get(`${BASE_URL}/api/products`);
  check(res, { "status is 200": (r) => r.status === 200 });
  sleep(0.1);
}
