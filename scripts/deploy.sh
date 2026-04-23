#!/bin/bash
##############################################################
# deploy.sh — Deploys the full autoscaling demo to EKS
# Usage: ./scripts/deploy.sh <ECR_REGISTRY>
# Example: ./scripts/deploy.sh 123456789.dkr.ecr.ap-south-1.amazonaws.com
##############################################################

set -e

ECR_REGISTRY=${1:-""}
AWS_REGION="ap-south-1"
IMAGE_NAME="autoscaling-demo-app"
IMAGE_TAG=${2:-"latest"}

echo ""
echo "=================================================="
echo "  Kubernetes Auto-Scaling Demo — Deploy"
echo "  By: Chilukuri Rajesh | github.com/Rajesh-210"
echo "=================================================="
echo ""

# Step 1: Verify cluster
echo "[1/6] Verifying EKS cluster connection..."
kubectl cluster-info --request-timeout=10s
echo "      Cluster OK"

# Step 2: Build and push Docker image
if [ -n "$ECR_REGISTRY" ]; then
    echo ""
    echo "[2/6] Building and pushing Docker image..."
    cd app
    docker build -t ${IMAGE_NAME}:${IMAGE_TAG} .
    aws ecr get-login-password --region ${AWS_REGION} | \
        docker login --username AWS --password-stdin ${ECR_REGISTRY}
    docker tag ${IMAGE_NAME}:${IMAGE_TAG} ${ECR_REGISTRY}/${IMAGE_NAME}:${IMAGE_TAG}
    docker push ${ECR_REGISTRY}/${IMAGE_NAME}:${IMAGE_TAG}
    cd ..

    # Update deployment with ECR image
    sed -i "s|<YOUR_ECR_REGISTRY>|${ECR_REGISTRY}|g" kubernetes/base/deployment.yaml
    echo "      Image pushed: ${ECR_REGISTRY}/${IMAGE_NAME}:${IMAGE_TAG}"
else
    echo "[2/6] Skipping Docker build (no ECR registry provided)"
fi

# Step 3: Deploy app
echo ""
echo "[3/6] Deploying application to Kubernetes..."
kubectl apply -f kubernetes/base/namespace.yaml
kubectl apply -f kubernetes/base/deployment.yaml
kubectl apply -f kubernetes/base/service.yaml
echo "      Application deployed"

# Step 4: Install metrics-server (required for HPA)
echo ""
echo "[4/6] Installing metrics-server (required for HPA)..."
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
echo "      metrics-server installed"

# Step 5: Apply HPA
echo ""
echo "[5/6] Applying HPA (min=2, max=10 pods)..."
kubectl apply -f kubernetes/hpa/hpa.yaml
echo "      HPA configured"

# Step 6: Apply monitoring and Grafana dashboard
echo ""
echo "[6/6] Applying monitoring rules and Grafana dashboard..."
kubectl apply -f kubernetes/monitoring/prometheus-rules.yaml
kubectl apply -f grafana/dashboards/hpa-demo-dashboard.yaml
echo "      Monitoring configured"

# Get app URL
echo ""
echo "==> Waiting for LoadBalancer IP (30s)..."
sleep 30
APP_URL=$(kubectl get svc autoscaling-demo-app -n autoscaling-demo \
    -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo "pending")

echo ""
echo "=================================================="
echo "  Deployment Complete!"
echo "=================================================="
echo ""
echo "  App URL: http://${APP_URL}"
echo ""
echo "  Monitor pods scaling:"
echo "    watch kubectl get pods -n autoscaling-demo"
echo "    watch kubectl get hpa -n autoscaling-demo"
echo ""
echo "  Run k6 load test:"
echo "    k6 run load-testing/k6/hpa-load-test.js -e APP_URL=http://${APP_URL}"
echo ""
echo "  Or run Locust UI:"
echo "    pip install locust"
echo "    locust -f load-testing/locust/locustfile.py --host=http://${APP_URL}"
echo "    Open: http://localhost:8089"
echo ""
