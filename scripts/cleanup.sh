#!/bin/bash
##############################################################
# cleanup.sh — Removes the autoscaling demo from the cluster
##############################################################

set -e
echo "Removing autoscaling demo..."

kubectl delete -f kubernetes/hpa/hpa.yaml                   --ignore-not-found
kubectl delete -f kubernetes/base/deployment.yaml           --ignore-not-found
kubectl delete -f kubernetes/base/service.yaml              --ignore-not-found
kubectl delete -f kubernetes/monitoring/prometheus-rules.yaml --ignore-not-found
kubectl delete -f grafana/dashboards/hpa-demo-dashboard.yaml --ignore-not-found
kubectl delete namespace autoscaling-demo                   --ignore-not-found

echo "Cleanup complete."
