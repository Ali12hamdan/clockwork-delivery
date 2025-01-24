"""Verify one complete trace by ID and by parent-child relationships."""

import json
import os
import time
from urllib.error import URLError
from urllib.request import urlopen


def get(url):
    with urlopen(url, timeout=5) as response:
        return json.load(response)


def verify(data):
    service = {key: proc["serviceName"] for key, proc in data["processes"].items()}
    spans = {(service[s["processID"]], s["operationName"]): s for s in data["spans"]}
    root = spans["clock-python", "GET /api/compare"]
    client = spans["clock-python", "request Go time"]
    peer = spans["clock-go", "GET /api/time"]
    for parent, child in [(root, client), (client, peer)]:
        assert any(
            ref["refType"] == "CHILD_OF" and ref["spanID"] == parent["spanID"]
            for ref in child["references"]
        ), child["operationName"]


if __name__ == "__main__":
    port = os.getenv("PYTHON_PORT", "5000")
    result = get(f"http://127.0.0.1:{port}/api/compare")
    trace_id = result["trace_id"]
    for attempt in range(25):
        try:
            trace = get("http://127.0.0.1:16686/api/traces/" + trace_id)["data"][0]
            verify(trace)
            break
        except (URLError, KeyError, IndexError, TypeError):
            if attempt == 24:
                raise
            time.sleep(1)
    print("Verified Flask → HTTP client → Go")
    print("http://127.0.0.1:16686/trace/" + trace_id)
