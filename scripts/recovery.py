"""Time a real failed scrape and restore the local Compose service on exit."""

import json
import os
import subprocess
import time
from urllib.error import HTTPError, URLError
from urllib.request import urlopen

COMPOSE = [
    "docker",
    "compose",
    "-f",
    "compose.yaml",
    "-f",
    "observability/compose.yaml",
]
PYTHON = "http://127.0.0.1:" + os.getenv("PYTHON_PORT", "5000")


def fetch(url):
    with urlopen(url, timeout=5) as response:
        return json.load(response)


def alert():
    response = fetch("http://127.0.0.1:9090/api/v1/alerts")
    return next(
        (
            item["state"]
            for item in response["data"]["alerts"]
            if item["labels"].get("alertname") == "ClockUnavailable"
            and item["labels"].get("job") == "go"
        ),
        "clear",
    )


def main():
    def event(message):
        print(f"+{time.monotonic() - started:5.1f}s  {message}", flush=True)

    def wait_for(expected):
        deadline = time.monotonic() + 115
        while time.monotonic() < deadline:
            if alert() == expected:
                event(f"ClockUnavailable {expected}")
                return
            time.sleep(1)
        raise TimeoutError(expected)

    assert fetch(PYTHON + "/api/compare")["go"] and alert() == "clear"
    started = time.monotonic()
    try:
        subprocess.run([*COMPOSE, "stop", "go"], check=True)
        event("Go stopped")
        try:
            fetch(PYTHON + "/api/compare")
        except HTTPError as exc:
            assert exc.code == 502
        else:
            raise AssertionError("Expected the comparison route to return 502")
        assert fetch(PYTHON + "/healthz")["status"] == "ok"
        event("Comparison returned 502. Flask health remained OK")
        wait_for("pending")
        wait_for("firing")
    finally:
        subprocess.run([*COMPOSE, "start", "go"], check=True)
        event("Go started")
    for _ in range(20):
        try:
            assert fetch(PYTHON + "/api/compare")["go"]
            break
        except URLError:
            time.sleep(1)
    else:
        raise TimeoutError("service recovery")
    event("Comparison recovered")
    wait_for("clear")


if __name__ == "__main__":
    main()
