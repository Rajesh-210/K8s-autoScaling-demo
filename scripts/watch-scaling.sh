#!/bin/bash
##############################################################
# watch-scaling.sh
# Opens a live terminal view of pods and HPA during load test.
# Run this in a separate terminal WHILE the load test is running.
#
# Usage: ./scripts/watch-scaling.sh
##############################################################

NAMESPACE="autoscaling-demo"
REFRESH=3

echo ""
echo "=================================================="
echo "  Live HPA Scaling Monitor"
echo "  Refresh: every ${REFRESH}s | Press Ctrl+C to stop"
echo "=================================================="
echo ""

while true; do
    clear
    echo "=================================================="
    echo "  K8s HPA Auto-Scaling — Live Monitor"
    echo "  $(date '+%Y-%m-%d %H:%M:%S')"
    echo "=================================================="

    echo ""
    echo "── HPA Status ─────────────────────────────────"
    kubectl get hpa -n ${NAMESPACE} 2>/dev/null || echo "  HPA not found"

    echo ""
    echo "── Pod Status ─────────────────────────────────"
    kubectl get pods -n ${NAMESPACE} -o wide 2>/dev/null || echo "  No pods found"

    echo ""
    echo "── Pod Count ──────────────────────────────────"
    TOTAL=$(kubectl get pods -n ${NAMESPACE} --no-headers 2>/dev/null | wc -l)
    RUNNING=$(kubectl get pods -n ${NAMESPACE} --field-selector=status.phase=Running --no-headers 2>/dev/null | wc -l)
    echo "  Total: ${TOTAL}  |  Running: ${RUNNING}"

    echo ""
    echo "── Top Pods (CPU/Memory) ───────────────────────"
    kubectl top pods -n ${NAMESPACE} 2>/dev/null || echo "  metrics-server not ready yet"

    echo ""
    echo "── Nodes ───────────────────────────────────────"
    kubectl get nodes 2>/dev/null | head -6

    echo ""
    echo "  Refreshing in ${REFRESH}s... (Ctrl+C to stop)"
    sleep ${REFRESH}
done
