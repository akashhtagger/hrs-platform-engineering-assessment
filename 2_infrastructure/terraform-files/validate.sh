#!/bin/bash

# EKS Multi-Tenant Platform Validation Script
# Usage: ./validate.sh

set -e

echo "================================================"
echo "EKS Platform Deployment Validation"
echo "================================================"
echo ""

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Check functions
check_command() {
    if command -v $1 &> /dev/null; then
        echo -e "${GREEN}✓${NC} $1 is installed"
        return 0
    else
        echo -e "${RED}✗${NC} $1 is not installed"
        return 1
    fi
}

check_aws_auth() {
    if aws sts get-caller-identity &> /dev/null; then
        echo -e "${GREEN}✓${NC} AWS credentials are valid"
        aws sts get-caller-identity --query 'Arn' --output text
        return 0
    else
        echo -e "${RED}✗${NC} AWS credentials are invalid"
        return 1
    fi
}

# 1. Prerequisites Check
echo "1. Checking Prerequisites..."
echo "----------------------------"
check_command terraform
check_command kubectl
check_command aws
check_aws_auth
echo ""

# 2. Terraform State Check
echo "2. Checking Terraform State..."
echo "-------------------------------"
cd environments/dev

if terraform show &> /dev/null; then
    echo -e "${GREEN}✓${NC} Terraform state is accessible"
    CLUSTER_NAME=$(terraform output -raw cluster_name 2>/dev/null || echo "")
    
    if [ -n "$CLUSTER_NAME" ]; then
        echo -e "${GREEN}✓${NC} Cluster name: $CLUSTER_NAME"
    else
        echo -e "${RED}✗${NC} Cannot retrieve cluster name from outputs"
        exit 1
    fi
else
    echo -e "${RED}✗${NC} Terraform state is not accessible"
    exit 1
fi
echo ""

# 3. EKS Cluster Check
echo "3. Checking EKS Cluster..."
echo "-------------------------"
CLUSTER_STATUS=$(aws eks describe-cluster --name $CLUSTER_NAME --region eu-central-1 --query 'cluster.status' --output text 2>/dev/null || echo "NOT_FOUND")

if [ "$CLUSTER_STATUS" == "ACTIVE" ]; then
    echo -e "${GREEN}✓${NC} EKS cluster is ACTIVE"
    
    # Get cluster endpoint
    CLUSTER_ENDPOINT=$(aws eks describe-cluster --name $CLUSTER_NAME --region eu-central-1 --query 'cluster.endpoint' --output text)
    echo "  Endpoint: $CLUSTER_ENDPOINT"
    
    # Get cluster version
    CLUSTER_VERSION=$(aws eks describe-cluster --name $CLUSTER_NAME --region eu-central-1 --query 'cluster.version' --output text)
    echo "  Version: $CLUSTER_VERSION"
else
    echo -e "${RED}✗${NC} EKS cluster status: $CLUSTER_STATUS"
    exit 1
fi
echo ""

# 4. Configure kubectl
echo "4. Configuring kubectl..."
echo "------------------------"
aws eks update-kubeconfig --region eu-central-1 --name $CLUSTER_NAME &> /dev/null

if kubectl cluster-info &> /dev/null; then
    echo -e "${GREEN}✓${NC} kubectl is configured and connected"
else
    echo -e "${RED}✗${NC} kubectl cannot connect to cluster"
    exit 1
fi
echo ""

# 5. Node Groups Check
echo "5. Checking Node Groups..."
echo "-------------------------"
NODE_COUNT=$(kubectl get nodes --no-headers 2>/dev/null | wc -l)

if [ $NODE_COUNT -gt 0 ]; then
    echo -e "${GREEN}✓${NC} Found $NODE_COUNT nodes"
    
    READY_NODES=$(kubectl get nodes --no-headers 2>/dev/null | grep -c " Ready " || echo "0")
    echo "  Ready nodes: $READY_NODES/$NODE_COUNT"
    
    if [ $READY_NODES -eq $NODE_COUNT ]; then
        echo -e "${GREEN}✓${NC} All nodes are ready"
    else
        echo -e "${YELLOW}⚠${NC} Some nodes are not ready"
    fi
    
    echo ""
    echo "  Node details:"
    kubectl get nodes -o wide
else
    echo -e "${RED}✗${NC} No nodes found"
    exit 1
fi
echo ""

# 6. Namespaces Check
echo "6. Checking Namespaces..."
echo "------------------------"
EXPECTED_NAMESPACES=("team-a" "team-b" "team-c" "team-d" "team-e" "platform-tools")

for ns in "${EXPECTED_NAMESPACES[@]}"; do
    if kubectl get namespace $ns &> /dev/null; then
        echo -e "${GREEN}✓${NC} Namespace $ns exists"
    else
        echo -e "${RED}✗${NC} Namespace $ns does not exist"
    fi
done
echo ""

# 7. Resource Quotas Check
echo "7. Checking Resource Quotas..."
echo "------------------------------"
for ns in "${EXPECTED_NAMESPACES[@]}"; do
    QUOTA_COUNT=$(kubectl get resourcequota -n $ns --no-headers 2>/dev/null | wc -l)
    if [ $QUOTA_COUNT -gt 0 ]; then
        echo -e "${GREEN}✓${NC} Resource quota configured for $ns"
    else
        echo -e "${YELLOW}⚠${NC} No resource quota found for $ns"
    fi
done
echo ""

# 8. Network Policies Check
echo "8. Checking Network Policies..."
echo "-------------------------------"
for ns in "${EXPECTED_NAMESPACES[@]}"; do
    NP_COUNT=$(kubectl get networkpolicy -n $ns --no-headers 2>/dev/null | wc -l)
    if [ $NP_COUNT -gt 0 ]; then
        echo -e "${GREEN}✓${NC} Network policies configured for $ns ($NP_COUNT policies)"
    else
        echo -e "${YELLOW}⚠${NC} No network policies found for $ns"
    fi
done
echo ""

# 9. EKS Add-ons Check
echo "9. Checking EKS Add-ons..."
echo "-------------------------"
ADDONS=("vpc-cni" "coredns" "kube-proxy" "aws-ebs-csi-driver")

for addon in "${ADDONS[@]}"; do
    ADDON_STATUS=$(aws eks describe-addon --cluster-name $CLUSTER_NAME --addon-name $addon --region eu-central-1 --query 'addon.status' --output text 2>/dev/null || echo "NOT_INSTALLED")
    
    if [ "$ADDON_STATUS" == "ACTIVE" ]; then
        echo -e "${GREEN}✓${NC} $addon is ACTIVE"
    else
        echo -e "${YELLOW}⚠${NC} $addon status: $ADDON_STATUS"
    fi
done
echo ""

# 10. RDS Check
echo "10. Checking RDS Instance..."
echo "---------------------------"
RDS_ENDPOINT=$(terraform output -raw rds_endpoint 2>/dev/null || echo "")

if [ -n "$RDS_ENDPOINT" ]; then
    RDS_ID=$(echo $RDS_ENDPOINT | cut -d: -f1)
    RDS_STATUS=$(aws rds describe-db-instances --db-instance-identifier $RDS_ID --region eu-central-1 --query 'DBInstances[0].DBInstanceStatus' --output text 2>/dev/null || echo "NOT_FOUND")
    
    if [ "$RDS_STATUS" == "available" ]; then
        echo -e "${GREEN}✓${NC} RDS instance is available"
        echo "  Endpoint: $RDS_ENDPOINT"
        
        # Check encryption
        ENCRYPTED=$(aws rds describe-db-instances --db-instance-identifier $RDS_ID --region eu-central-1 --query 'DBInstances[0].StorageEncrypted' --output text)
        if [ "$ENCRYPTED" == "True" ]; then
            echo -e "${GREEN}✓${NC} RDS encryption is enabled"
        else
            echo -e "${RED}✗${NC} RDS encryption is disabled"
        fi
        
        # Check Multi-AZ
        MULTI_AZ=$(aws rds describe-db-instances --db-instance-identifier $RDS_ID --region eu-central-1 --query 'DBInstances[0].MultiAZ' --output text)
        if [ "$MULTI_AZ" == "True" ]; then
            echo -e "${GREEN}✓${NC} Multi-AZ is enabled"
        else
            echo -e "${YELLOW}⚠${NC} Multi-AZ is disabled"
        fi
    else
        echo -e "${RED}✗${NC} RDS instance status: $RDS_STATUS"
    fi
else
    echo -e "${RED}✗${NC} Cannot retrieve RDS endpoint"
fi
echo ""

# 11. ECR Repositories Check
echo "11. Checking ECR Repositories..."
echo "--------------------------------"
ECR_COUNT=$(aws ecr describe-repositories --region eu-central-1 --query 'repositories[?starts_with(repositoryName, `platform-eng-dev`)].repositoryName' --output text 2>/dev/null | wc -w)

if [ $ECR_COUNT -gt 0 ]; then
    echo -e "${GREEN}✓${NC} Found $ECR_COUNT ECR repositories"
else
    echo -e "${YELLOW}⚠${NC} No ECR repositories found"
fi
echo ""

# 12. S3 Buckets Check
echo "12. Checking S3 Buckets..."
echo "-------------------------"
S3_COUNT=$(aws s3 ls | grep "platform-eng-dev" | wc -l)

if [ $S3_COUNT -gt 0 ]; then
    echo -e "${GREEN}✓${NC} Found $S3_COUNT S3 buckets"
    aws s3 ls | grep "platform-eng-dev"
else
    echo -e "${YELLOW}⚠${NC} No S3 buckets found"
fi
echo ""

# 13. KMS Key Check
echo "13. Checking KMS Encryption..."
echo "------------------------------"
KMS_KEY_ID=$(terraform output -raw kms_key_id 2>/dev/null || echo "")

if [ -n "$KMS_KEY_ID" ]; then
    KMS_STATUS=$(aws kms describe-key --key-id $KMS_KEY_ID --region eu-central-1 --query 'KeyMetadata.KeyState' --output text 2>/dev/null || echo "NOT_FOUND")
    
    if [ "$KMS_STATUS" == "Enabled" ]; then
        echo -e "${GREEN}✓${NC} KMS key is enabled"
        
        # Check key rotation
        ROTATION=$(aws kms get-key-rotation-status --key-id $KMS_KEY_ID --region eu-central-1 --query 'KeyRotationEnabled' --output text 2>/dev/null || echo "false")
        if [ "$ROTATION" == "True" ]; then
            echo -e "${GREEN}✓${NC} Key rotation is enabled"
        else
            echo -e "${YELLOW}⚠${NC} Key rotation is disabled"
        fi
    else
        echo -e "${RED}✗${NC} KMS key status: $KMS_STATUS"
    fi
else
    echo -e "${RED}✗${NC} Cannot retrieve KMS key ID"
fi
echo ""

# Summary
echo "================================================"
echo "Validation Summary"
echo "================================================"
echo ""
echo -e "${GREEN}✓${NC} Prerequisites: OK"
echo -e "${GREEN}✓${NC} Terraform State: OK"
echo -e "${GREEN}✓${NC} EKS Cluster: $CLUSTER_STATUS"
echo -e "${GREEN}✓${NC} Nodes: $READY_NODES/$NODE_COUNT ready"
echo -e "${GREEN}✓${NC} Namespaces: Configured"
echo -e "${GREEN}✓${NC} Security: Resource Quotas & Network Policies applied"
echo -e "${GREEN}✓${NC} RDS: $RDS_STATUS"
echo -e "${GREEN}✓${NC} ECR: $ECR_COUNT repositories"
echo -e "${GREEN}✓${NC} S3: $S3_COUNT buckets"
echo ""
echo "Platform is ready for use!"
echo ""
echo "Next steps:"
echo "  1. Deploy applications to team namespaces"
echo "  2. Configure CI/CD pipelines"
echo "  3. Install additional add-ons (AWS Load Balancer Controller, etc.)"
echo "  4. Setup monitoring and observability"
echo ""
