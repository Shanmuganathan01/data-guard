# DataGuard - Kind (Kubernetes IN Docker) Deployment
# Run this from the project root directory in PowerShell.

$ErrorActionPreference = "Stop"
$CLUSTER_NAME = "dataguard"

Write-Host ""
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "  DataGuard - Kind Deployment" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan

# Step 1: Check Docker is running
Write-Host ""
Write-Host "[Step 1] Checking Docker daemon..." -ForegroundColor Yellow
try {
    $dockerVer = docker info --format "{{.ServerVersion}}" 2>$null
    Write-Host "  [OK] Docker $dockerVer is running" -ForegroundColor Green
}
catch {
    Write-Host "  [FAIL] Docker is not running. Please start Docker Desktop first." -ForegroundColor Red
    exit 1
}

# Step 2: Create Kind cluster (or reuse existing)
Write-Host ""
Write-Host "[Step 2] Setting up Kind cluster '$CLUSTER_NAME'..." -ForegroundColor Yellow
$existingClusters = kind get clusters 2>$null
$clusterExists = $false
if ($existingClusters) {
    foreach ($c in $existingClusters) {
        if ($c.Trim() -eq $CLUSTER_NAME) {
            $clusterExists = $true
            break
        }
    }
}

if ($clusterExists) {
    Write-Host "  [INFO] Cluster '$CLUSTER_NAME' already exists, reusing it." -ForegroundColor Cyan
}
else {
    Write-Host "  Creating cluster with port mappings..."
    kind create cluster --name $CLUSTER_NAME --config kind-config.yaml --wait 60s
    Write-Host "  [OK] Kind cluster '$CLUSTER_NAME' created!" -ForegroundColor Green
}

# Set kubectl context
kubectl cluster-info --context "kind-$CLUSTER_NAME" 2>$null | Out-Null

# Step 3: Install Calico CNI for NetworkPolicy support
Write-Host ""
Write-Host "[Step 3] Installing Calico CNI (NetworkPolicy enforcement)..." -ForegroundColor Yellow

$calicoInstalled = $false
try {
    $ErrorActionPreference = "Continue"
    $calicoNs = kubectl get namespace calico-apiserver --no-headers 2>&1
    if ($LASTEXITCODE -eq 0) {
        $calicoInstalled = $true
    }
    $ErrorActionPreference = "Stop"
}
catch {
    $ErrorActionPreference = "Stop"
}

if ($calicoInstalled) {
    Write-Host "  [INFO] Calico is already installed, skipping." -ForegroundColor Cyan
}
else {
    Write-Host "  Installing Calico operator..."
    $ErrorActionPreference = "Continue"
    kubectl create -f https://raw.githubusercontent.com/projectcalico/calico/v3.29.3/manifests/tigera-operator.yaml 2>&1 | Out-Null
    $ErrorActionPreference = "Stop"

    Write-Host "  Installing Calico custom resources..."
    $ErrorActionPreference = "Continue"
    kubectl create -f https://raw.githubusercontent.com/projectcalico/calico/v3.29.3/manifests/custom-resources.yaml 2>&1 | Out-Null
    $ErrorActionPreference = "Stop"

    Write-Host "  Waiting for Calico pods to be ready (this may take 1-2 minutes)..."
    $retries = 0
    $maxRetries = 24
    while ($retries -lt $maxRetries) {
        Start-Sleep -Seconds 10
        $retries++
        $ErrorActionPreference = "Continue"
        $readyPods = kubectl get pods -n calico-apiserver --no-headers 2>&1
        $ErrorActionPreference = "Stop"
        $runningCount = 0
        if ($readyPods -and $LASTEXITCODE -eq 0) {
            foreach ($line in $readyPods) {
                if ("$line" -match "Running") {
                    $runningCount++
                }
            }
        }
        if ($runningCount -ge 1) {
            Write-Host "  [OK] Calico is ready!" -ForegroundColor Green
            break
        }
        Write-Host "  [WAIT] Calico starting... ($retries/$maxRetries)"
    }
    if ($retries -ge $maxRetries) {
        Write-Host "  [WARN] Calico may not be fully ready yet. Proceeding anyway..." -ForegroundColor DarkYellow
    }
}

# Step 4: Build Docker images
Write-Host ""
Write-Host "[Step 4] Building Docker images..." -ForegroundColor Yellow
docker build -t dataguard-enforcer:latest -f Dockerfile.enforcer .
docker build -t dataguard-payment:latest  -f Dockerfile.payment  .
docker build -t dataguard-health:latest   -f Dockerfile.health   .
Write-Host "  [OK] All 3 images built!" -ForegroundColor Green

# Step 5: Load images into Kind cluster
Write-Host ""
Write-Host "[Step 5] Loading images into Kind cluster..." -ForegroundColor Yellow
kind load docker-image dataguard-enforcer:latest --name $CLUSTER_NAME
kind load docker-image dataguard-payment:latest  --name $CLUSTER_NAME
kind load docker-image dataguard-health:latest   --name $CLUSTER_NAME
Write-Host "  [OK] All images loaded into Kind!" -ForegroundColor Green

# Step 6: Deploy Kubernetes manifests
Write-Host ""
Write-Host "[Step 6] Deploying to Kubernetes..." -ForegroundColor Yellow
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/configmap.yaml
kubectl apply -f k8s/enforcer.yaml
kubectl apply -f k8s/payment-service.yaml
kubectl apply -f k8s/health-service.yaml
kubectl apply -f k8s/network-policies.yaml
Write-Host "  [OK] All manifests applied!" -ForegroundColor Green

# Step 7: Wait for pods
Write-Host ""
Write-Host "[Step 7] Waiting for pods to start..." -ForegroundColor Yellow
kubectl wait --namespace=dataguard --for=condition=ready pod --all --timeout=120s
Write-Host "  [OK] All pods ready!" -ForegroundColor Green

# Step 8: Show status
Write-Host ""
Write-Host "[Step 8] Cluster Status" -ForegroundColor Yellow
Write-Host "----------------------------------------------"
kubectl get pods -n dataguard -o wide
Write-Host ""
kubectl get svc -n dataguard
Write-Host ""
kubectl get networkpolicies -n dataguard

# Step 9: Access info
Write-Host ""
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "  DataGuard is LIVE on Kind!" -ForegroundColor Green
Write-Host ""
Write-Host "  Access URLs (localhost):" -ForegroundColor White
Write-Host "    Guardian Enforcer : http://localhost:30080" -ForegroundColor White
Write-Host "    Payment Service   : http://localhost:30501" -ForegroundColor White
Write-Host "    Health Service    : http://localhost:30502" -ForegroundColor White
Write-Host ""
Write-Host "  Dashboard:" -ForegroundColor White
Write-Host "    Open index.html and set GUARDIAN to:" -ForegroundColor White
Write-Host "    http://localhost:30080" -ForegroundColor White
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host ""
