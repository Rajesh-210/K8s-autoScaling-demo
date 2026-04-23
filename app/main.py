from fastapi import FastAPI
from prometheus_client import Counter, Histogram, Gauge, generate_latest, CONTENT_TYPE_LATEST
from starlette.responses import Response
import time, math, os

app = FastAPI(title="K8s AutoScaling Demo App")

# ── Prometheus Metrics ────────────────────────────────────
REQUEST_COUNT   = Counter('app_request_total', 'Total requests', ['method', 'endpoint', 'status'])
REQUEST_LATENCY = Histogram('app_request_latency_seconds', 'Request latency', ['endpoint'])
ACTIVE_REQUESTS = Gauge('app_active_requests', 'Currently active requests')
CPU_BURN_GAUGE  = Gauge('app_cpu_burn_level', 'Current CPU burn level')

@app.get("/")
def root():
    REQUEST_COUNT.labels(method='GET', endpoint='/', status=200).inc()
    return {
        "app": "K8s AutoScaling Demo",
        "pod": os.getenv("HOSTNAME", "unknown"),
        "node": os.getenv("NODE_NAME", "unknown"),
        "version": "1.0.0",
        "endpoints": ["/health", "/metrics", "/cpu-burn", "/memory-burn", "/stress"]
    }

@app.get("/health")
def health():
    return {"status": "healthy", "pod": os.getenv("HOSTNAME", "unknown")}

@app.get("/metrics")
def metrics():
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)

@app.get("/cpu-burn")
def cpu_burn(duration: int = 1, intensity: int = 50):
    """
    Burns CPU for `duration` seconds at `intensity` (1-100).
    Used by load tests to trigger HPA scale-up.
    """
    ACTIVE_REQUESTS.inc()
    CPU_BURN_GAUGE.set(intensity)
    start = time.time()

    # Burn CPU with math operations
    end_time = start + duration
    while time.time() < end_time:
        for _ in range(intensity * 1000):
            math.sqrt(math.factorial(100))

    elapsed = time.time() - start
    ACTIVE_REQUESTS.dec()
    CPU_BURN_GAUGE.set(0)
    REQUEST_COUNT.labels(method='GET', endpoint='/cpu-burn', status=200).inc()
    REQUEST_LATENCY.labels(endpoint='/cpu-burn').observe(elapsed)

    return {
        "message": "CPU burn complete",
        "pod": os.getenv("HOSTNAME", "unknown"),
        "duration_seconds": round(elapsed, 2),
        "intensity": intensity
    }

@app.get("/stress")
def stress(requests_count: int = 100):
    """
    Simulates high-load processing — used for realistic HPA testing.
    """
    ACTIVE_REQUESTS.inc()
    start = time.time()

    result = 0
    for i in range(requests_count * 10000):
        result += math.sqrt(i)

    elapsed = time.time() - start
    ACTIVE_REQUESTS.dec()
    REQUEST_COUNT.labels(method='GET', endpoint='/stress', status=200).inc()
    REQUEST_LATENCY.labels(endpoint='/stress').observe(elapsed)

    return {
        "pod": os.getenv("HOSTNAME", "unknown"),
        "computed": round(result, 2),
        "elapsed_ms": round(elapsed * 1000, 2)
    }

@app.get("/pod-info")
def pod_info():
    """Returns which pod handled this request — great for showing HPA in action."""
    return {
        "pod_name":   os.getenv("HOSTNAME", "unknown"),
        "node_name":  os.getenv("NODE_NAME", "unknown"),
        "namespace":  os.getenv("POD_NAMESPACE", "unknown"),
        "pod_ip":     os.getenv("POD_IP", "unknown"),
    }
