import os

import requests
from flask import Flask, jsonify

from common import init_app

app = Flask(__name__)
init_app(app, "frontend")
BACKEND = os.getenv("BACKEND_URL", "http://backend:8081")


@app.get("/")
def index():
    return jsonify(service="frontend", message="eks-sre-lab demo")


@app.get("/orders/<int:order_id>")
def order(order_id):
    try:
        r = requests.get(f"{BACKEND}/orders/{order_id}", timeout=2)
    except requests.RequestException:
        return jsonify(error="backend unreachable"), 502
    return jsonify(r.json()), r.status_code
