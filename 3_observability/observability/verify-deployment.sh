#!/bin/bash
# Deployment Verification Script for OTel Collector + New Relic

set -e

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo "========================================"
echo " OTel Collector Deployment Verification"
echo "========================================"
echo ""

# Check namespace
echo -n "Checking namespace... "
if kubectl get namespace observability &> /dev/null; then
    echo -e "${GREEN}✓ OK${NC}"
else
    echo -e "${RED}✗ FAILED${NC}"
    echo "Run: kubectl apply -f otel/00-namespace.yaml"
    exit 1
fi

# Check secret
echo -n "Checking New Relic secret... "
if kubectl get secret -n observability newrelic-license-key &> /dev/null; then
    echo -e "${GREEN}✓ OK${NC}"
else
    echo -e "${RED}✗ FAILED${NC}"
    echo "Run: kubectl create secret generic newrelic-license-key --from-literal=license-key='YOUR_KEY' -n observability"
    exit 1
fi

# Check ServiceAccount
echo -n "Checking ServiceAccount... "
if kubectl get serviceaccount -n observability otel-collector &> /dev/null; then
    echo -e "${GREEN}✓ OK${NC}"
else
    echo -e "${RED}✗ FAILED${NC}"
    exit 1
fi

# Check RBAC
echo -n "Checking RBAC roles... "
if kubectl get clusterrole otel-collector &> /dev/null && \
   kubectl get clusterrolebinding otel-collector &> /dev/null; then
    echo -e "${GREEN}✓ OK${NC}"
else
    echo -e "${RED}✗ FAILED${NC}"
    exit 1
fi

# Check ConfigMap
echo -n "Checking ConfigMap... "
if kubectl get configmap -n observability otel-collector-config &> /dev/null; then
    echo -e "${GREEN}✓ OK${NC}"
else
    echo -e "${RED}✗ FAILED${NC}"
    exit 1
fi

# Check Deployment
echo -n "Checking Deployment... "
if kubectl get deployment -n observability otel-collector-deployment &> /dev/null; then
    READY=$(kubectl get deployment -n observability otel-collector-deployment -o jsonpath='{.status.readyReplicas}')
    DESIRED=$(kubectl get deployment -n observability otel-collector-deployment -o jsonpath='{.spec.replicas}')
    if [ "$READY" == "$DESIRED" ]; then
        echo -e "${GREEN}✓ OK ($READY/$DESIRED ready)${NC}"
    else
        echo -e "${YELLOW}⚠ WARNING ($READY/$DESIRED ready)${NC}"
    fi
else
    echo -e "${RED}✗ FAILED${NC}"
    exit 1
fi

# Check DaemonSet
echo -n "Checking DaemonSet... "
if kubectl get daemonset -n observability otel-collector-daemonset &> /dev/null; then
    READY=$(kubectl get daemonset -n observability otel-collector-daemonset -o jsonpath='{.status.numberReady}')
    DESIRED=$(kubectl get daemonset -n observability otel-collector-daemonset -o jsonpath='{.status.desiredNumberScheduled}')
    if [ "$READY" == "$DESIRED" ]; then
        echo -e "${GREEN}✓ OK ($READY/$DESIRED ready)${NC}"
    else
        echo -e "${YELLOW}⚠ WARNING ($READY/$DESIRED ready)${NC}"
    fi
else
    echo -e "${RED}✗ FAILED${NC}"
    exit 1
fi

# Check Service
echo -n "Checking Service... "
if kubectl get service -n observability otel-collector &> /dev/null; then
    echo -e "${GREEN}✓ OK${NC}"
else
    echo -e "${RED}✗ FAILED${NC}"
    exit 1
fi

echo ""
echo "========================================"
echo " Pod Status"
echo "========================================"
kubectl get pods -n observability -o wide

echo ""
echo "========================================"
echo " Health Check"
echo "========================================"
DEPLOYMENT_POD=$(kubectl get pod -n observability -l component=deployment -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
if [ -n "$DEPLOYMENT_POD" ]; then
    echo -n "Testing collector health endpoint... "
    if kubectl exec -n observability "$DEPLOYMENT_POD" -- wget -qO- http://localhost:13133 &> /dev/null; then
        echo -e "${GREEN}✓ OK${NC}"
    else
        echo -e "${RED}✗ FAILED${NC}"
    fi
else
    echo -e "${YELLOW}⚠ No deployment pod found${NC}"
fi

echo ""
echo "========================================"
echo " Recent Logs (Last 10 Lines)"
echo "========================================"
if [ -n "$DEPLOYMENT_POD" ]; then
    kubectl logs -n observability "$DEPLOYMENT_POD" --tail=10
fi

echo ""
echo "========================================"
echo " Verification Complete"
echo "========================================"
echo ""
echo "Next steps:"
echo "1. Check New Relic for incoming data: https://one.newrelic.com"
echo "2. Navigate to Explorer > Kubernetes"
echo "3. Select your cluster: production-eks-cluster"
echo ""
echo "Troubleshooting:"
echo "  View logs: kubectl logs -n observability -l app=otel-collector --tail=50"
echo "  Port-forward: kubectl port-forward -n observability svc/otel-collector 8888:8888"
echo "  Metrics: curl http://localhost:8888/metrics"
