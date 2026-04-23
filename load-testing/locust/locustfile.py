"""
Locust Load Test — HPA Scale-Up Demo
Alternative to k6, runs in browser UI for visual demo.

Install:  pip install locust
Usage:    locust -f load-testing/locust/locustfile.py --host=http://<your-app-url>
Then:     Open http://localhost:8089 → Set users=50, spawn rate=5 → Start

Watch pods scale in another terminal:
  watch kubectl get pods -n autoscaling-demo
  watch kubectl get hpa -n autoscaling-demo
"""

from locust import HttpUser, task, between
import random


class AutoScalingDemoUser(HttpUser):
    """
    Simulates a real user hitting the demo app.
    Mix of CPU-burn, stress, and health check requests.
    """
    wait_time = between(0.1, 0.5)

    @task(5)
    def cpu_burn(self):
        """Heavy CPU task — triggers HPA scale-up"""
        intensity = random.randint(60, 90)
        with self.client.get(
            f"/cpu-burn?duration=1&intensity={intensity}",
            name="/cpu-burn",
            catch_response=True
        ) as response:
            if response.status_code == 200:
                data = response.json()
                response.success()
            else:
                response.failure(f"Got status {response.status_code}")

    @task(3)
    def stress(self):
        """Medium stress task"""
        with self.client.get(
            "/stress?requests_count=30",
            name="/stress",
            catch_response=True
        ) as response:
            if response.status_code == 200:
                response.success()
            else:
                response.failure(f"Got status {response.status_code}")

    @task(2)
    def health_check(self):
        """Lightweight health check"""
        self.client.get("/health", name="/health")

    @task(1)
    def pod_info(self):
        """Check which pod handled request — shows load distribution"""
        self.client.get("/pod-info", name="/pod-info")


class SpikeUser(HttpUser):
    """
    Aggressive spike user — sends requests with no wait.
    Use this user type to simulate a flash crowd scenario.
    """
    wait_time = between(0, 0.1)

    @task
    def spike_cpu(self):
        self.client.get("/cpu-burn?duration=1&intensity=100", name="/cpu-burn-spike")
