# Demo app

Three pieces: `frontend` (public API), `backend` (reads an order and counts reads in Redis) and Redis.
Both services expose `/healthz` and Prometheus `/metrics` (`http_requests_total`, `http_request_duration_seconds`).

Failure switches (environment variables, used by the drills):

| Variable | Effect |
|---|---|
| `FAIL_RATE=0.3` | 30% of requests return HTTP 500 |
| `EXTRA_LATENCY_MS=600` | adds 600 ms to every request |
| `CRASH_ON_START=true` | the container exits at startup (crash loop) |

Run locally: `cd app && docker compose up --build`, then `curl localhost:8080/orders/1`.
Example: `FAIL_RATE=1 docker compose up -d backend` makes the backend fail every request.
