"""Shared Flask helpers: request metrics, health endpoints and failure switches.

Failure switches are plain environment variables, so a drill is just a config change
(Helm value or env var) and the behaviour is easy to explain:
  FAIL_RATE        0.0-1.0  fraction of requests that return HTTP 500
  EXTRA_LATENCY_MS integer  added delay on every request
  CRASH_ON_START   "true"   process exits at startup (crash-loop drill)
"""
import os
import random
import sys
import time

from flask import Response, g, jsonify, request
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

REQUESTS = Counter("http_requests_total", "HTTP requests", ["service", "route", "status"])
LATENCY = Histogram(
    "http_request_duration_seconds",
    "HTTP request latency in seconds",
    ["service", "route"],
    buckets=(0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0),
)


def init_app(app, service):
    if os.getenv("CRASH_ON_START", "false").lower() == "true":
        print(f"{service}: CRASH_ON_START is set, exiting", file=sys.stderr)
        sys.exit(1)

    fail_rate = float(os.getenv("FAIL_RATE", "0"))
    extra_latency = int(os.getenv("EXTRA_LATENCY_MS", "0")) / 1000.0

    @app.before_request
    def _start():
        g.t0 = time.perf_counter()
        if request.path in ("/healthz", "/metrics"):
            return None
        if extra_latency:
            time.sleep(extra_latency)
        if fail_rate and random.random() < fail_rate:
            return jsonify(error="injected failure"), 500
        return None

    @app.after_request
    def _record(resp):
        route = request.url_rule.rule if request.url_rule else "unmatched"
        if route not in ("/healthz", "/metrics"):
            REQUESTS.labels(service, route, str(resp.status_code)).inc()
            LATENCY.labels(service, route).observe(time.perf_counter() - g.t0)
        return resp

    @app.get("/healthz")
    def healthz():
        return jsonify(status="ok", service=service)

    @app.get("/metrics")
    def metrics():
        return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)
