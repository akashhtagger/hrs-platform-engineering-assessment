# Deployment Guide - EKS Multi-Tenant Platform

## Pre-Deployment Checklist

### 1. AWS Account Setup

- [ ] AWS Account with administrative access
- [ ] AWS CLI installed and configured
- [ ] Valid AWS credentials with required permissions
- [ ] Region: `eu-central-1` accessible

### 2. Local Tools Installation

```bash
# Terraform
brew install terraform  # macOS
# or download from https://www.terraform.io/downloads

# kubectl
brew install kubectl    # macOS

# AWS IAM Authenticator
brew install aws-iam-authenticator  # macOS

# Verify installations
terraform version  # Should be >= 1.5
kubectl version --client
aws --version
```

### 3. AWS Resource Quotas

Verify you have sufficient AWS quotas:

```bash
# Check VPC limits
aws service-quotas get-service-quota \
  --service-code vpc \
  --quota-code L-F678F1CE \
  --region eu-central-1

# Check EKS limits
aws service-quotas get-service-quota \
  --service-code eks \
  --quota-code L-1194D53C \
  --region eu-central-1
```

Required quotas:
- VPCs: At least 1
- Elastic IPs: At least 2
- NAT Gateways: At least 2
- EKS Clusters: At least 1
- EC2 Instances (t3.medium): At least 10

## Step-by-Step Deployment

### Step 1: Prepare Backend Infrastructure

```bash
# Set variables
export AWS_REGION=eu-central-1
export STATE_BUCKET=my-terraform-state-$(date +%s)
export DYNAMODB_TABLE=terraform-state-lock

# Create S3 bucket
aws s3api create-bucket \
  --bucket $STATE_BUCKET \
  --region $AWS_REGION \
  --create-bucket-configuration LocationConstraint=$AWS_REGION

# Enable versioning
aws s3api put-bucket-versioning \
  --bucket $STATE_BUCKET \
  --versioning-configuration Status=Enabled

# Enable encryption
aws s3api put-bucket-encryption \
  --bucket $STATE_BUCKET \
  --server-side-encryption-configuration '{
    "Rules": [{
      "ApplyServerSideEncryptionByDefault": {
        "SSEAlgorithm": "AES256"
      }
    }]
  }'

# Create DynamoDB table
aws dynamodb create-table \
  --table-name $DYNAMODB_TABLE \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region $AWS_REGION

echo "Backend bucket: $STATE_BUCKET"
```

### Step 2: Configure Terraform Backend

Update `environments/dev/providers.tf`:

```hcl
backend "s3" {
  bucket         = "my-terraform-state-XXXXXXXXXX"  # Use your bucket name
  key            = "eks-platform/dev/terraform.tfstate"
  region         = "eu-central-1"
  encrypt        = true
  dynamodb_table = "terraform-state-lock"
}
```

### Step 3: Customize Configuration

Edit `environments/dev/terraform.tfvars`:

```hcl
# Project identification
project_name = "mycompany"
environment  = "dev"

# Networking
vpc_cidr = "10.0.0.0/16"

# EKS Configuration
cluster_version = "1.31"
cluster_endpoint_public_access = true  # Set to false for production

# Node Configuration
node_instance_type    = "t3.medium"
node_desired_capacity = 3
node_min_capacity     = 2
node_max_capacity     = 10

# Database
rds_instance_class          = "db.t3.medium"
rds_allocated_storage       = 100
rds_multi_az                = true
rds_deletion_protection     = true
rds_backup_retention_period = 7
```

### Step 4: Initialize Terraform

```bash
cd environments/dev

# Initialize
terraform init

# Expected output:
# Terraform has been successfully initialized!
```

### Step 5: Validate Configuration

```bash
# Validate syntax
terraform validate

# Check formatting
terraform fmt -check -recursive

# Review the plan
terraform plan -out=tfplan

# Review outputs - this shows what will be created
```

### Step 6: Deploy Infrastructure

```bash
# Apply the plan
terraform apply tfplan

# Or apply directly (with approval prompt)
terraform apply

# Type 'yes' when prompted
```

**Deployment Duration**: Approximately 15-20 minutes

Expected progress:
1. VPC and networking (2-3 min)
2. IAM roles (1-2 min)
3. EKS cluster (8-10 min)
4. Node groups (3-5 min)
5. RDS, S3, ECR (2-3 min)
6. Kubernetes resources (1-2 min)

### Step 7: Verify Deployment

```bash
# Check Terraform state
terraform show

# Verify AWS resources
aws eks describe-cluster \
  --name $(terraform output -raw cluster_name) \
  --region eu-central-1

# Configure kubectl
aws eks update-kubeconfig \
  --region eu-central-1 \
  --name $(terraform output -raw cluster_name)

# Verify cluster access
kubectl get nodes
kubectl get namespaces
kubectl get all -n team-a

# Check node status
kubectl get nodes -o wide

# Verify all namespaces created
kubectl get ns | grep team-
```

### Step 8: Post-Deployment Configuration

#### Configure RBAC Access

```bash
# Create cluster admin user mapping (example)
kubectl apply -f - <<EOF
apiVersion: v1
kind: ConfigMap
metadata:
  name: aws-auth
  namespace: kube-system
data:
  mapUsers: |
    - userarn: arn:aws:iam::ACCOUNT_ID:user/admin
      username: admin
      groups:
        - system:masters
EOF
```

#### Deploy Sample Application

```bash
# Deploy to team-a namespace
kubectl apply -n team-a -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: nginx-test
spec:
  replicas: 2
  selector:
    matchLabels:
      app: nginx
  template:
    metadata:
      labels:
        app: nginx
    spec:
      containers:
      - name: nginx
        image: nginx:latest
        resources:
          requests:
            cpu: 100m
            memory: 128Mi
          limits:
            cpu: 200m
            memory: 256Mi
EOF

# Verify deployment
kubectl get pods -n team-a
```

## Post-Deployment Validation

### Infrastructure Validation Checklist

- [ ] VPC created with correct CIDR
- [ ] 2 public and 2 private subnets
- [ ] NAT Gateways operational
- [ ] EKS cluster in ACTIVE state
- [ ] Node groups with desired capacity
- [ ] All nodes in Ready state
- [ ] Team namespaces created
- [ ] Resource quotas applied
- [ ] Network policies active
- [ ] ECR repositories created
- [ ] RDS instance available
- [ ] S3 buckets created with encryption

### Security Validation

```bash
# Check encryption on RDS
aws rds describe-db-instances \
  --db-instance-identifier $(terraform output -raw rds_endpoint | cut -d: -f1) \
  --query 'DBInstances[0].StorageEncrypted'

# Verify KMS encryption
aws kms describe-key \
  --key-id $(terraform output -raw kms_key_id)

# Check Network Policies
kubectl get networkpolicies -A

# Verify Resource Quotas
kubectl get resourcequota -A
```

### Connectivity Tests

```bash
# Test DNS resolution
kubectl run -it --rm debug \
  --image=busybox \
  --restart=Never \
  -n team-a \
  -- nslookup kubernetes.default

# Test RDS connectivity from pod
kubectl run -it --rm psql-test \
  --image=postgres:16 \
  --restart=Never \
  -n team-a \
  -- psql -h $(terraform output -raw rds_endpoint) \
       -U $(terraform output -raw rds_master_username) \
       -d platformdb
```

## Troubleshooting Common Issues

### Issue: Backend initialization fails

```bash
# Check bucket exists
aws s3 ls s3://$STATE_BUCKET

# Verify DynamoDB table
aws dynamodb describe-table --table-name terraform-state-lock
```

### Issue: EKS cluster creation timeout

```bash
# Check CloudFormation stacks
aws cloudformation list-stacks \
  --stack-status-filter CREATE_IN_PROGRESS CREATE_FAILED \
  --region eu-central-1

# Review EKS events
aws eks describe-cluster \
  --name platform-eng-dev-eks \
  --region eu-central-1 \
  --query 'cluster.status'
```

### Issue: Nodes not joining cluster

```bash
# Check node group status
aws eks list-nodegroups \
  --cluster-name platform-eng-dev-eks \
  --region eu-central-1

# Describe specific node group
aws eks describe-nodegroup \
  --cluster-name platform-eng-dev-eks \
  --nodegroup-name general-purpose \
  --region eu-central-1

# Check Auto Scaling Group
aws autoscaling describe-auto-scaling-groups \
  --query 'AutoScalingGroups[?contains(Tags[?Key==`eks:cluster-name`].Value, `platform-eng-dev-eks`)]'
```

### Issue: kubectl access denied

```bash
# Verify AWS credentials
aws sts get-caller-identity

# Re-configure kubeconfig
aws eks update-kubeconfig \
  --region eu-central-1 \
  --name platform-eng-dev-eks

# Test with verbose output
kubectl get nodes -v=8
```

## Rolling Back

If deployment fails or needs rollback:

```bash
# Destroy specific resources
terraform destroy -target=module.kubernetes_bootstrap
terraform destroy -target=module.node_groups

# Or destroy everything
terraform destroy

# Type 'yes' to confirm
```

## Next Steps

After successful deployment:

1. **Configure CI/CD**: Set up pipelines for application deployment
2. **Install Add-ons**: Deploy AWS Load Balancer Controller, Cluster Autoscaler
3. **Setup Monitoring**: Deploy Prometheus, Grafana, or integrate with New Relic
4. **Configure Logging**: Set up Fluent Bit or OpenTelemetry collectors
5. **Enable GitOps**: Install ArgoCD or Flux for declarative deployments
6. **Implement Secrets Management**: Configure External Secrets Operator
7. **Setup Backup**: Configure Velero for cluster backups

## Support and Documentation

- AWS EKS Documentation: https://docs.aws.amazon.com/eks/
- Terraform AWS Provider: https://registry.terraform.io/providers/hashicorp/aws/
- Kubernetes Documentation: https://kubernetes.io/docs/

---

**Deployment Time Estimate**: 20-30 minutes  
**Region**: eu-central-1  
**Cost Estimate**: ~$200-300/month (varies by usage)
