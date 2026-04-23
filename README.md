# Kubernetes Auto-Scaling Demo with Load Testing

A complete demonstration of Kubernetes Horizontal Pod Autoscaler (HPA) and Cluster Autoscaler in action. Runs a real load test that drives CPU usage up, watches pods automatically scale from 2 → 10, and monitors everything live in Grafana.

---

## What Happens During This Demo

```
Load Test Starts
      │
      ▼
CPU usage rises above 50% threshold
      │
      ▼
HPA detects high CPU via metrics-server
      │
      ▼
HPA scales pods: 2 → 4 → 6 → 8 → 10
      │
      ▼
If nodes are full → Cluster Autoscaler adds a new node
      │
      ▼
Load test ends → CPU drops
      │
      ▼
HPA waits 3min stabilization window
      │
      ▼
HPA scales pods back down: 10 → 5 → 2
```

---

## Architecture

```
┌─────────────────────────────────────────────────────────┐
│                autoscaling-demo namespace                │
│                                                          │
│  ┌──────────────────────────────────────────────────┐   │
│  │  Deployment: autoscaling-demo-app                │   │
│  │                                                  │   │
│  │  Pod1  Pod2  Pod3  Pod4  ...up to Pod10          │   │
│  │  (scales based on CPU > 50%)                     │   │
│  └──────────────────────────────────────────────────┘   │
│                      ▲                                   │
│              ┌───────┴────────┐                         │
│              │      HPA       │                         │
│              │  min=2, max=10 │                         │
│              └───────┬────────┘                         │
│                      │ reads                            │
│              ┌───────┴────────┐                         │
│              │ metrics-server │                         │
│              └────────────────┘                         │
└─────────────────────────────────────────────────────────┘
         ▲ if nodes full
┌────────┴──────────────┐
│   Cluster Autoscaler  │
│ adds/removes EKS nodes│
└───────────────────────┘
         ▲
┌────────┴──────────────┐    ┌──────────────────────────┐
│   k6 / Locust         │    │  Grafana Dashboard       │
│  (Load Generator)     │    │  (Watch pods scale live) │
└───────────────────────┘    └──────────────────────────┘
```

---

## Project Structure

```
project5-k8s-autoscaling/
├── app/
│   ├── main.py              # FastAPI app with /cpu-burn and /stress endpoints
│   ├── requirements.txt
│   └── Dockerfile
├── kubernetes/
│   ├── base/
│   │   ├── namespace.yaml   # autoscaling-demo namespace
│   │   ├── deployment.yaml  # Deployment with CPU/memory resource limits
│   │   └── service.yaml     # LoadBalancer service
│   ├── hpa/
│   │   └── hpa.yaml         # HPA: min=2, max=10, CPU@50%, Memory@70%
│   ├── vpa/
│   │   └── vpa.yaml         # VPA: resource recommendations (mode=Off)
│   ├── cluster-autoscaler/
│   │   └── cluster-autoscaler.yaml  # Node-level auto-scaling
│   └── monitoring/
│       └── prometheus-rules.yaml    # HPA scaling alerts
├── load-testing/
│   ├── k6/
│   │   ├── hpa-load-test.js  # 15-min ramp test (triggers HPA)
│   │   └── spike-test.js     # Sudden spike test
│   └── locust/
│       └── locustfile.py     # Browser UI load test
├── grafana/
│   └── dashboards/
│       └── hpa-demo-dashboard.yaml  # Live pod count + CPU + latency charts
└── scripts/
    ├── deploy.sh             # Full deployment script
    ├── watch-scaling.sh      # Live terminal monitor
    └── cleanup.sh            # Remove everything
```

---

## Quick Start

### Step 1: Deploy

```bash
chmod +x scripts/deploy.sh
./scripts/deploy.sh <YOUR_ECR_REGISTRY>
```

Get the app URL:
```bash
kubectl get svc autoscaling-demo-app -n autoscaling-demo
```

### Step 2: Open Live Monitor (Terminal 1)

```bash
chmod +x scripts/watch-scaling.sh
./scripts/watch-scaling.sh
```

You will see a live view updating every 3 seconds:
```
── HPA Status ──────────────────────────────────
NAME                        MINPODS   MAXPODS   REPLICAS   CPU
autoscaling-demo-app-hpa    2         10        2          5%

── Pod Status ──────────────────────────────────
NAME                               READY   STATUS    NODE
autoscaling-demo-app-xxx-aaa       1/1     Running   node-1
autoscaling-demo-app-xxx-bbb       1/1     Running   node-2
```

### Step 3: Run Load Test (Terminal 2)

**Option A — k6:**
```bash
# Install k6: https://k6.io/docs/getting-started/installation/
k6 run load-testing/k6/hpa-load-test.js \
    -e APP_URL=http://<YOUR_APP_URL>
```

**Option B — Locust (with browser UI):**
```bash
pip install locust
locust -f load-testing/locust/locustfile.py \
    --host=http://<YOUR_APP_URL>
# Open: http://localhost:8089
# Set: Users=50, Spawn rate=5 → Start
```

### Step 4: Watch It Scale!

In Terminal 1, you'll see pods go from **2 → up to 10** as load increases:
```
── Pod Count ──────────────────────────────────
  Total: 8  |  Running: 8          ← pods scaled up!

── HPA Status ─────────────────────────────────
NAME                        REPLICAS   CPU
autoscaling-demo-app-hpa    8          78%
```

### Step 5: Watch Scale Down

Stop the load test. After ~3 minutes (stabilization window), pods scale back down to 2.

### Step 6: View Grafana Dashboard

```bash
kubectl port-forward svc/kube-prometheus-stack-grafana 3000:80 -n monitoring
```
Open http://localhost:3000 → Dashboards → **HPA Autoscaling Demo**

---

## HPA Configuration Explained

```yaml
minReplicas: 2    # Always keep at least 2 pods running
maxReplicas: 10   # Never exceed 10 pods

metrics:
  - cpu:    averageUtilization: 50  # Scale up when avg CPU > 50%
  - memory: averageUtilization: 70  # Scale up when avg memory > 70%

behavior:
  scaleUp:
    stabilizationWindowSeconds: 30   # Scale up after 30s of high load
    policies:
      - type: Pods, value: 2         # Add max 2 pods every 30s

  scaleDown:
    stabilizationWindowSeconds: 180  # Wait 3 min before scaling down
    policies:
      - type: Pods, value: 1         # Remove max 1 pod per minute
```

---

## Expected Results (Screenshot Targets)

| Phase | Pods | CPU | What to screenshot |
|-------|------|-----|-------------------|
| Before load test | 2 | ~5% | HPA at minimum |
| During ramp-up | 4-6 | ~60% | HPA scaling up |
| Peak load | 8-10 | ~80% | HPA at/near max |
| After load test | 2-3 | ~10% | HPA scaling down |

---

## Key Achievements

- Demonstrated HPA scaling from **2 → 10 pods** under real CPU load
- Configured smart scale-down with **3-minute stabilization window** to prevent flapping
- Combined **pod-level HPA** + **node-level Cluster Autoscaler** for full elasticity
- Built real-time **Grafana dashboard** capturing the scale-up event visually
- Load tested with **k6** (15-min ramp) and **Locust** (browser UI) scenarios

---

## Author

**Chilukuri Rajesh** — DevOps Engineer  
GitHub: [github.com/Rajesh-210](https://github.com/Rajesh-210)
