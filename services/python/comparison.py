"""A traced comparison request. Only the configured internal peer is contacted."""

import json
import os
from urllib.request import Request, urlopen

from flask import request
from opentelemetry import trace
from opentelemetry.exporter.otlp.proto.http.trace_exporter import OTLPSpanExporter
from opentelemetry.sdk.resources import Resource
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor
from opentelemetry.trace.propagation.tracecontext import TraceContextTextMapPropagator


def register_comparison(app, clock):
    provider = TracerProvider(
        resource=Resource.create({"service.name": "clock-python"})
    )
    if os.getenv("OTEL_EXPORTER_OTLP_ENDPOINT"):
        provider.add_span_processor(BatchSpanProcessor(OTLPSpanExporter(timeout=3)))
    tracer = provider.get_tracer(__name__)
    propagation = TraceContextTextMapPropagator()
    peer = os.getenv("GO_ORIGIN", "http://127.0.0.1:8080").rstrip("/")

    @app.get("/api/compare")
    def compare():
        with tracer.start_as_current_span(
            "GET /api/compare",
            context=propagation.extract(request.headers),
            kind=trace.SpanKind.SERVER,
        ) as span:
            trace_id = f"{span.get_span_context().trace_id:032x}"
            local_time = clock()
            try:
                with tracer.start_as_current_span(
                    "request Go time", kind=trace.SpanKind.CLIENT
                ):
                    headers = {}
                    propagation.inject(headers)
                    req = Request(peer + "/api/time", headers=headers)
                    with urlopen(req, timeout=2) as response:
                        remote = json.load(response)
                    if (
                        remote["service"] != "go"
                        or remote["timezone"] != "Europe/Moscow"
                    ):
                        raise ValueError("unexpected time response")
                    remote_time = remote["time"]
            except (OSError, ValueError, KeyError, TypeError):
                span.set_status(trace.StatusCode.ERROR, "Go unavailable")
                return {"error": "Go clock unavailable", "trace_id": trace_id}, 502
            return (
                {"python": local_time, "go": remote_time, "trace_id": trace_id},
                200,
                {"Cache-Control": "no-store"},
            )
