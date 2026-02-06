# Multi-Tenant EKS Platform - Terraform Infrastructure

Production-grade Terraform implementation for deploying a scalable, multi-tenant Kubernetes platform on Amazon EKS in the `eu-central-1` region.

## 🏗️ Architecture Overview

This infrastructure implements a **pooled multi-tenancy model** with namespace isolation, designed to support 20-50+ engineering teams on a shared EKS cluster.

### Key Components

- **VPC**: Multi-AZ networking with public/private subnets
- **EKS Cluster**: Managed Kubernetes control plane (v1.31)
- **Managed Node Groups**: Auto-scaling worker nodes across AZs
- **Multi-Tenancy**: Namespace isolation with RBAC, Network Policies, Resource Quotas
- **Container Registry**: Amazon ECR repositories per team
- **Database**: Multi-AZ PostgreSQL RDS with encryption
- **Storage**: S3 buckets for artifacts, logs, and backups
- **Security**: KMS encryption, IAM roles, IRSA for pod-level permissions
- **Observability**: IAM roles prepared for OpenTelemetry and New Relic

## 📁 Project Structure

```
terraform-eks-platform/
├── modules/
│   ├── vpc/                      # VPC with public/private subnets, NAT
│   ├── eks/                      # EKS cluster, add-ons, OIDC provider
│   ├── node-groups/              # Managed node groups with autoscaling
│   ├── ecr/                      # ECR repositories with scanning
│   ├── rds/                      # PostgreSQL RDS with Multi-AZ
│   ├── s3/                       # S3 buckets with encryption
│   ├── iam/                      # IAM roles for EKS, nodes, IRSA
│   └── kubernetes-bootstrap/     # Namespaces, RBAC, Network Policies
└── environments/
    └── dev/
        ├── main.tf               # Module orchestration
        ├── providers.tf          # Provider configuration
        ├── variables.tf          # Input variables
        ├── outputs.tf            # Output values
        └── terraform.tfvars      # Variable values
```

## 🚀 Quick Start

### Prerequisites

1. **AWS CLI** configured with appropriate credentials
2. **Terraform** >= 1.5
3. **kubectl** for Kubernetes access
4. **aws-iam-authenticator** for EKS authentication

### Required IAM Permissions

Your AWS user/role needs the following permissions:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "ec2:*",
        "eks:*",
        "iam:*",
        "kms:*",
        "logs:*",
        "rds:*",
        "s3:*",
        "ecr:*",
        "secretsmanager:*",
        "autoscaling:*",
        "elasticloadbalancing:*"
      ],
      "Resource": "*"
    }
  ]
}
```

### Initial Setup

#### 1. Configure Backend State Storage

Create S3 bucket and DynamoDB table for Terraform state:

```bash
# Create S3 bucket for state
aws s3 mb s3://your-terraform-state-bucket --region eu-central-1

# Enable versioning
aws s3api put-bucket-versioning \
  --bucket your-terraform-state-bucket \
  --versioning-configuration Status=Enabled

# Create DynamoDB table for state locking
aws dynamodb create-table \
  --table-name terraform-state-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --provisioned-throughput ReadCapacityUnits=5,WriteCapacityUnits=5 \
  --region eu-central-1

# Create KMS key for state encryption
aws kms create-key --description "Terraform state encryption" --region eu-central-1
aws kms create-alias --alias-name alias/terraform-state --target-key-id <KEY_ID>
```

#### 2. Update Backend Configuration

Edit `environments/dev/providers.tf` and update the backend block:

```hcl
backend "s3" {
  bucket         = "your-terraform-state-bucket"  # Update this
  key            = "eks-platform/dev/terraform.tfstate"
  region         = "eu-central-1"
  encrypt        = true
  dynamodb_table = "terraform-state-lock"
  kms_key_id     = "alias/terraform-state"        # Update if needed
}
```

#### 3. Review and Customize Variables

Edit `environments/dev/terraform.tfvars`:

```hcl
# Customize these values
project_name = "platform-eng"
environment  = "dev"
cost_center  = "engineering"

# Node group sizing
node_desired_capacity = 3
node_min_capacity     = 2
node_max_capacity     = 10
node_instance_type    = "t3.medium"

# RDS configuration
rds_instance_class    = "db.t3.medium"
rds_multi_az          = true
rds_deletion_protection = true
```

### Deployment

```bash
# Navigate to environment directory
cd environments/dev

# Initialize Terraform
terraform init

# Review the execution plan
terraform plan

# Apply the configuration
terraform apply

# Confirm with 'yes' when prompted
```

**Expected deployment time**: 15-20 minutes

### Post-Deployment Configuration

#### 1. Configure kubectl

```bash
# Get the kubeconfig
aws eks update-kubeconfig \
  --region eu-central-1 \
  --name platform-eng-dev-eks

# Verify cluster access
kubectl get nodes
kubectl get namespaces
```

#### 2. Verify Multi-Tenant Setup

```bash
# Check created namespaces
kubectl get namespaces

# Expected output:
# team-a
# team-b
# team-c
# team-d
# team-e
# platform-tools

# Check resource quotas
kubectl get resourcequota -n team-a

# Check network policies
kubectl get networkpolicies -n team-a
```

#### 3. Retrieve Database Credentials

```bash
# Get RDS password from Secrets Manager
aws secretsmanager get-secret-value \
  --secret-id $(terraform output -raw rds_password_secret_arn) \
  --region eu-central-1 \
  --query SecretString \
  --output text

# Get RDS endpoint
terraform output rds_endpoint
```

#### 4. Access ECR Repositories

```bash
# Get ECR login token
aws ecr get-login-password --region eu-central-1 | \
  docker login --username AWS --password-stdin \
  $(aws sts get-caller-identity --query Account --output text).dkr.ecr.eu-central-1.amazonaws.com

# List repositories
terraform output ecr_repositories
```

## 🔒 Security Features

### Encryption

- **EKS Secrets**: Encrypted using KMS
- **RDS**: Encrypted at rest with KMS
- **S3**: Server-side encryption with KMS
- **EBS Volumes**: Encrypted by default

### Network Security

- **Private Subnets**: All worker nodes in private subnets
- **Network Policies**: Deny-all by default, explicit allow rules
- **Security Groups**: Least-privilege access
- **VPC Flow Logs**: Network traffic logging

### IAM & RBAC

- **IRSA**: IAM Roles for Service Accounts per namespace
- **Pod Security Standards**: Restricted policy enforcement
- **RBAC Roles**: Developer and Viewer roles per namespace
- **Least Privilege**: Minimal permissions for all roles

## 📊 Multi-Tenancy Configuration

### Namespace Isolation

Each team namespace includes:

- **Resource Quota**:
  - CPU: 4 cores request, 8 cores limit
  - Memory: 8Gi request, 16Gi limit
  - Pods: Maximum 20
  - Services: Maximum 10

- **Limit Ranges**:
  - Default container CPU: 100m request, 500m limit
  - Default container memory: 128Mi request, 512Mi limit

- **Network Policies**:
  - Deny all ingress by default
  - Allow within namespace
  - Allow DNS queries

- **IRSA Role**: Dedicated IAM role for pod-level AWS access

### Adding New Teams

To add a new team namespace:

1. Edit `environments/dev/main.tf`:

```hcl
locals {
  team_namespaces = [
    "team-a",
    "team-b",
    "team-c",
    "team-d",
    "team-e",
    "team-f",  # Add new team
    "platform-tools"
  ]
}
```

2. Apply changes:

```bash
terraform apply
```

## 🔄 Operations

### Scaling Nodes

Modify `terraform.tfvars`:

```hcl
node_desired_capacity = 5
node_min_capacity     = 3
node_max_capacity     = 15
```

Apply changes:

```bash
terraform apply
```

### Upgrading Kubernetes Version

1. Update `cluster_version` in `terraform.tfvars`:

```hcl
cluster_version = "1.32"
```

2. Apply in stages:

```bash
# Update control plane
terraform apply -target=module.eks

# Update node groups (one at a time for zero downtime)
terraform apply -target=module.node_groups
```

### Backup and Disaster Recovery

**RDS Backups**:
- Automated daily backups with 7-day retention
- Point-in-time recovery enabled
- Cross-region replication (configure manually if needed)

**Infrastructure State**:
- Terraform state stored in S3 with versioning
- DynamoDB table for state locking

**Recovery**:
```bash
# Restore infrastructure from state
terraform init
terraform plan
terraform apply
```

## 🛠️ Maintenance

### Viewing Logs

```bash
# EKS control plane logs
aws logs tail /aws/eks/platform-eng-dev-eks/cluster --follow

# RDS logs
aws rds describe-db-log-files --db-instance-identifier platform-eng-dev-postgres
```

### Monitoring

Access CloudWatch metrics:
- EKS cluster metrics
- RDS performance metrics
- VPC Flow Logs

```bash
# Get cluster status
aws eks describe-cluster --name platform-eng-dev-eks --region eu-central-1
```

## 🧹 Cleanup

**⚠️ WARNING**: This will destroy all resources and data!

```bash
# Disable deletion protection first
terraform apply -var="rds_deletion_protection=false"

# Destroy all resources
terraform destroy

# Confirm with 'yes' when prompted
```

## 📝 Outputs

Key outputs after deployment:

```bash
# View all outputs
terraform output

# Specific outputs
terraform output cluster_endpoint
terraform output rds_endpoint
terraform output ecr_repositories
terraform output configure_kubectl
```

## 🔧 Troubleshooting

### Issue: Cannot connect to cluster

```bash
# Verify AWS credentials
aws sts get-caller-identity

# Update kubeconfig
aws eks update-kubeconfig --region eu-central-1 --name platform-eng-dev-eks

# Test connection
kubectl cluster-info
```

### Issue: Nodes not joining cluster

```bash
# Check node group status
aws eks describe-nodegroup \
  --cluster-name platform-eng-dev-eks \
  --nodegroup-name general-purpose \
  --region eu-central-1

# Check CloudWatch logs
aws logs tail /aws/eks/platform-eng-dev-eks/cluster --follow
```

### Issue: Terraform state locked

```bash
# Force unlock (use with caution)
terraform force-unlock <LOCK_ID>
```

## 📚 Additional Resources

- [EKS Best Practices Guide](https://aws.github.io/aws-eks-best-practices/)
- [Terraform AWS Provider Docs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [Kubernetes Documentation](https://kubernetes.io/docs/)

## 🤝 Contributing

This infrastructure follows GitOps principles:

1. Make changes in a feature branch
2. Test with `terraform plan`
3. Submit for review
4. Apply after approval

## 📄 License

This infrastructure code is provided for evaluation purposes.

---

**Deployed Region**: `eu-central-1`  
**Terraform Version**: >= 1.5  
**AWS Provider Version**: ~> 5.0
