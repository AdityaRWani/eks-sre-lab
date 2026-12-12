import os

import redis
from flask import Flask, jsonify

from common import init_app

app = Flask(__name__)
init_app(app, "backend")
cache = redis.Redis(host=os.getenv("REDIS_HOST", "redis"), port=6379, socket_timeout=1)


@app.get("/orders/<int:order_id>")
def get_order(order_id):
    """Return a fake order and count how many times it was read (state lives in Redis)."""
    try:
        reads = cache.incr(f"order:{order_id}:reads")
    except redis.RedisError:
        return jsonify(error="redis unavailable"), 503
    return jsonify(order_id=order_id, item="widget", reads=int(reads))
