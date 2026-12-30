#!/bin/bash
# ──────────────────────────────────────────────────────────
#  DataGuard — Kubernetes Deployment Script (Minikube)
#  Run this from the project root directory.
# ──────────────────────────────────────────────────────────

set -e

echo "=============================================="
echo "  🛡️  DataGuard — Kubernetes Deployment"
echo "=============================================="

# Step 1: Check Minikube is running
echo ""
echo "▶ Step 1: Checking Minikube status..."
minikube status || {
    echo "⚠️  Minikube is not running. Starting it now..."
    minikube start --driver=docker --cpus=2 --memory=2048
}

# Step 2: Enable NetworkPolicy support (Calico CNI)
echo ""
echo "▶ Step 2: Enabling NetworkPolicy support..."
minikube addons enable network-policy 2>/dev/null || echo "  (Network policy addon may already be enabled or use --cni=calico at start)"

# Step 3: Point Docker CLI to Minikube's Docker daemon
echo ""
echo "▶ Step 3: Configuring Docker to build inside Minikube..."
eval $(minikube docker-env)

# Step 4: Build Docker images inside Minikube
echo ""
echo "▶ Step 4: Building Docker images..."
docker build -t dataguard-enforcer:latest -f Dockerfile.enforcer .
docker build -t dataguard-payment:latest  -f Dockerfile.payment  .
docker build -t dataguard-health:latest   -f Dockerfile.health   .
echo "  ✅ All 3 images built successfully!"

# Step 5: Apply Kubernetes manifests
echo ""
echo "▶ Step 5: Deploying to Kubernetes..."
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/configmap.yaml
kubectl apply -f k8s/enforcer.yaml
kubectl apply -f k8s/payment-service.yaml
kubectl apply -f k8s/health-service.yaml
kubectl apply -f k8s/network-policies.yaml
echo "  ✅ All manifests applied!"

# Step 6: Wait for pods to be ready
echo ""
echo "▶ Step 6: Waiting for pods to start..."
kubectl wait --namespace=dataguard --for=condition=ready pod --all --timeout=120s

# Step 7: Show status
echo ""
echo "▶ Step 7: Cluster Status"
echo "----------------------------------------------"
kubectl get pods -n dataguard -o wide
echo ""
kubectl get svc -n dataguard
echo ""
kubectl get networkpolicies -n dataguard

# Step 8: Get access URL
echo ""
echo "=============================================="
MINIKUBE_IP=$(minikube ip)
echo "  🌐 Dashboard URL:"
echo "  Open index.html and change GUARDIAN to:"
echo "  http://${MINIKUBE_IP}:30080"
echo ""
echo "  Or run: minikube service enforcer -n dataguard --url"
echo "=============================================="
echo ""
echo "  ✅ DataGuard is LIVE on Kubernetes!"
echo ""
