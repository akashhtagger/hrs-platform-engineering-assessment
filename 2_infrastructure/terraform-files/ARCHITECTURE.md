# Architecture Documentation

## Platform Overview

This multi-tenant EKS platform implements a **pooled tenancy model** where multiple teams share the same Kubernetes cluster with namespace-level isolation. This architecture balances resource efficiency with security and team autonomy.

## Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              AWS Region: eu-central-1                        │
│                                                                              │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │                         VPC (10.0.0.0/16)                              │ │
│  │                                                                        │ │
│  │  ┌──────────────────────┐           ┌──────────────────────┐         │ │
│  │  │   Availability       │           │   Availability       │         │ │
│  │  │   Zone A             │           │   Zone B             │         │ │
│  │  │                      │           │                      │         │ │
│  │  │  ┌────────────────┐  │           │  ┌────────────────┐ │         │ │
│  │  │  │ Public Subnet  │  │           │  │ Public Subnet  │ │         │ │
│  │  │  │ 10.0.0.0/24    │  │           │  │ 10.0.1.0/24    │ │         │ │
│  │  │  │                │  │           │  │                │ │         │ │
│  │  │  │ - NAT Gateway  │  │           │  │ - NAT Gateway  │ │         │ │
│  │  │  │ - ALB          │  │           │  │ - ALB          │ │         │ │
│  │  │  └────────────────┘  │           │  └────────────────┘ │         │ │
│  │  │         │             │           │         │           │         │ │
│  │  │  ┌──────▼──────────┐ │           │  ┌──────▼─────────┐│         │ │
│  │  │  │ Private Subnet  │ │           │  │ Private Subnet ││         │ │
│  │  │  │ 10.0.10.0/24    │ │           │  │ 10.0.11.0/24   ││         │ │
│  │  │  │                 │ │           │  │                ││         │ │
│  │  │  │ - EKS Nodes     │ │           │  │ - EKS Nodes    ││         │ │
│  │  │  │ - RDS Standby   │ │           │  │ - RDS Primary  ││         │ │
│  │  │  └─────────────────┘ │           │  └────────────────┘│         │ │
│  │  └──────────────────────┘           └──────────────────────┘         │ │
│  │                                                                        │ │
│  └────────────────────────────────────────────────────────────────────────┘ │
│                                                                              │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │                         EKS Cluster (v1.31)                            │ │
│  │                                                                        │ │
│  │  ┌──────────────────────────────────────────────────────────────────┐ │ │
│  │  │                     Control Plane (Managed)                      │ │ │
│  │  │  - API Server    - Controller Manager    - Scheduler            │ │ │
│  │  │  - etcd (encrypted)                                              │ │ │
│  │  └──────────────────────────────────────────────────────────────────┘ │ │
│  │                                                                        │ │
│  │  ┌──────────────────────────────────────────────────────────────────┐ │ │
│  │  │                        Node Groups                               │ │ │
│  │  │                                                                  │ │ │
│  │  │  ┌─────────────────┐         ┌─────────────────┐              │ │ │
│  │  │  │ General Purpose │         │ Spot Workers    │              │ │ │
│  │  │  │ (On-Demand)     │         │ (Spot)          │              │ │ │
│  │  │  │                 │         │                 │              │ │ │
│  │  │  │ t3.medium       │         │ t3.medium       │              │ │ │
│  │  │  │ Min: 2          │         │ Min: 0          │              │ │ │
│  │  │  │ Max: 10         │         │ Max: 10         │              │ │ │
│  │  │  │ Desired: 3      │         │ Desired: 2      │              │ │ │
│  │  │  └─────────────────┘         └─────────────────┘              │ │ │
│  │  └──────────────────────────────────────────────────────────────────┘ │ │
│  │                                                                        │ │
│  │  ┌──────────────────────────────────────────────────────────────────┐ │ │
│  │  │                    Team Namespaces (Multi-Tenancy)               │ │ │
│  │  │                                                                  │ │ │
│  │  │  team-a  │  team-b  │  team-c  │  team-d  │  team-e  │ ...     │ │ │
│  │  │                                                                  │ │ │
│  │  │  Each namespace includes:                                       │ │ │
│  │  │  ✓ Resource Quotas (CPU/Memory limits)                         │ │ │
│  │  │  ✓ Limit Ranges (Default requests/limits)                      │ │ │
│  │  │  ✓ Network Policies (Ingress/Egress rules)                     │ │ │
│  │  │  ✓ RBAC Roles (Developer, Viewer)                              │ │ │
│  │  │  ✓ Service Accounts with IRSA                                  │ │ │
│  │  └──────────────────────────────────────────────────────────────────┘ │ │
│  └────────────────────────────────────────────────────────────────────────┘ │
│                                                                              │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │                         Supporting Services                            │ │
│  │                                                                        │ │
│  │  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐               │ │
│  │  │ RDS PostgreSQL│  │     ECR      │  │      S3      │               │ │
│  │  │               │  │              │  │              │               │ │
│  │  │ Multi-AZ      │  │ Team repos   │  │ - Artifacts  │               │ │
│  │  │ Encrypted     │  │ Image scan   │  │ - Logs       │               │ │
│  │  │ Auto-backup   │  │ Lifecycle    │  │ - Backups    │               │ │
│  │  └──────────────┘  └──────────────┘  └──────────────┘               │ │
│  │                                                                        │ │
│  │  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐               │ │
│  │  │  KMS Keys     │  │   Secrets    │  │  CloudWatch  │               │ │
│  │  │               │  │   Manager    │  │              │               │ │
│  │  │ Platform key  │  │ RDS password │  │ Logs/Metrics │               │ │
│  │  │ Auto-rotation │  │ App configs  │  │ Alarms       │               │ │
│  │  └──────────────┘  └──────────────┘  └──────────────┘               │ │
│  └────────────────────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────────────────────┘
```

## Network Architecture

### VPC Design

- **CIDR Block**: 10.0.0.0/16 (65,536 IPs)
- **Availability Zones**: 2 (eu-central-1a, eu-central-1b)
- **Subnet Strategy**:
  - Public Subnets: 10.0.0.0/24, 10.0.1.0/24 (512 IPs each)
  - Private Subnets: 10.0.10.0/24, 10.0.11.0/24 (512 IPs each)

### Internet Connectivity

- **Internet Gateway**: Single IGW for VPC
- **NAT Gateways**: One per AZ for high availability
- **Route Tables**:
  - Public: Routes to Internet Gateway
  - Private: Routes to NAT Gateway in same AZ

### Network Segmentation

```
Public Subnets (0.0.0.0/0 → IGW)
├── Application Load Balancers
├── NAT Gateways
└── Bastion hosts (if needed)

Private Subnets (0.0.0.0/0 → NAT)
├── EKS Worker Nodes
├── RDS Instances
└── Application Pods
```

## Compute Architecture

### EKS Control Plane

- **Version**: Kubernetes 1.31
- **Managed by AWS**: Automatic HA across 3 AZs
- **API Endpoint**: 
  - Private access: Enabled
  - Public access: Configurable (enabled by default)
- **Encryption**: Secrets encrypted with KMS

### Node Groups

#### General Purpose (On-Demand)
- **Instance Type**: t3.medium (2 vCPU, 4 GiB RAM)
- **Scaling**: 
  - Minimum: 2 nodes
  - Desired: 3 nodes
  - Maximum: 10 nodes
- **Disk**: 50 GB gp3 EBS
- **Use Case**: Production workloads requiring stability

#### Spot Workers
- **Instance Types**: t3.medium, t3a.medium
- **Scaling**:
  - Minimum: 0 nodes
  - Desired: 2 nodes
  - Maximum: 10 nodes
- **Use Case**: Batch jobs, development workloads
- **Taint**: `spot=true:NoSchedule`

### Pod Autoscaling

Cluster supports:
- **Horizontal Pod Autoscaler (HPA)**: Scale replicas based on metrics
- **Vertical Pod Autoscaler (VPA)**: Adjust resource requests/limits
- **Cluster Autoscaler**: Add/remove nodes based on pending pods

## Multi-Tenancy Model

### Namespace Isolation

Each team receives:

```yaml
Namespace: team-{name}
├── ResourceQuota:
│   ├── CPU: 4 cores request, 8 cores limit
│   ├── Memory: 8Gi request, 16Gi limit
│   ├── Pods: Maximum 20
│   └── Services: Maximum 10
│
├── LimitRange:
│   └── Container defaults:
│       ├── CPU: 100m request, 500m limit
│       └── Memory: 128Mi request, 512Mi limit
│
├── NetworkPolicies:
│   ├── Deny all ingress (default)
│   ├── Allow within namespace
│   └── Allow DNS to kube-system
│
├── RBAC:
│   ├── team-developer: Full access in namespace
│   └── team-viewer: Read-only access
│
└── IRSA:
    └── Service account with IAM role for AWS access
```

### Security Boundaries

1. **Network Layer**: NetworkPolicies enforce traffic rules
2. **Compute Layer**: Resource quotas prevent resource exhaustion
3. **Storage Layer**: PVC quotas limit storage consumption
4. **API Layer**: RBAC controls Kubernetes API access
5. **Cloud Layer**: IRSA provides scoped AWS permissions

## Data Architecture

### Database (RDS PostgreSQL)

- **Engine**: PostgreSQL 16.1
- **Instance Class**: db.t3.medium (2 vCPU, 4 GiB RAM)
- **Storage**:
  - Initial: 100 GB gp3
  - Auto-scaling: Up to 500 GB
- **High Availability**: Multi-AZ with synchronous replication
- **Encryption**: 
  - At-rest: KMS encryption
  - In-transit: SSL/TLS enforced
- **Backups**:
  - Automated daily backups
  - Retention: 7 days
  - Point-in-time recovery enabled

### Object Storage (S3)

#### Artifacts Bucket
- **Purpose**: Application artifacts, build outputs
- **Versioning**: Enabled
- **Lifecycle**: Old versions deleted after 90 days
- **Encryption**: KMS (SSE-KMS)

#### Logs Bucket
- **Purpose**: Application and infrastructure logs
- **Versioning**: Disabled
- **Lifecycle**: Logs expire after 90 days
- **Encryption**: KMS (SSE-KMS)

#### Backups Bucket
- **Purpose**: Database backups, configuration backups
- **Versioning**: Enabled
- **Lifecycle**: Transition to Glacier after 30 days
- **Encryption**: KMS (SSE-KMS)

### Container Registry (ECR)

- **Repositories**: One per team + shared repositories
- **Image Scanning**: Enabled on push
- **Lifecycle Policy**:
  - Keep last 30 tagged images
  - Expire untagged images after 7 days
- **Encryption**: KMS encryption

## Security Architecture

### Encryption

- **In-Transit**:
  - TLS 1.2+ for all API communications
  - SSL for RDS connections
  - HTTPS for S3 access

- **At-Rest**:
  - EKS secrets: KMS encrypted
  - EBS volumes: KMS encrypted
  - RDS: KMS encrypted
  - S3: KMS encrypted
  - ECR: KMS encrypted

### IAM Strategy

#### EKS Cluster Role
- Permissions: Manage cluster resources
- Trust: EKS service principal

#### Node Role
- Permissions: EC2, ECR, CloudWatch, SSM
- Trust: EC2 service principal

#### IRSA Roles (per team)
- Permissions: Team-specific AWS resources
- Trust: EKS OIDC provider + namespace service account

#### Service Roles
- AWS Load Balancer Controller
- EBS CSI Driver
- Cluster Autoscaler
- OpenTelemetry Collector

### Network Security

- **Security Groups**:
  - Cluster SG: Control plane access
  - Node SG: Worker node communication
  - RDS SG: Database access from VPC only

- **VPC Flow Logs**: Network traffic monitoring

- **Private Subnets**: No direct internet access

## Observability Architecture

### Logging

- **Control Plane Logs**: CloudWatch Logs
  - API server
  - Audit logs
  - Authenticator
  - Controller manager
  - Scheduler

- **Application Logs**: 
  - Collected via Fluent Bit or OpenTelemetry
  - Stored in CloudWatch or external system

### Metrics

- **Cluster Metrics**: 
  - CloudWatch Container Insights
  - Prometheus (optional)

- **Application Metrics**:
  - OpenTelemetry collector
  - Export to New Relic or CloudWatch

### Monitoring

- **CloudWatch Alarms**:
  - RDS CPU utilization
  - RDS free memory
  - RDS storage space

- **Kubernetes Events**: 
  - Audit logs in CloudWatch

## Scaling Strategy

### Horizontal Scaling

1. **Pod Level**: HPA scales replicas based on CPU/memory
2. **Node Level**: Cluster Autoscaler adds nodes for pending pods
3. **Application Level**: Custom metrics via KEDA (optional)

### Vertical Scaling

1. **VPA**: Recommends and applies resource adjustments
2. **RDS**: Storage auto-scaling up to 500 GB
3. **Node Groups**: Change instance types via Terraform

## Disaster Recovery

### Backup Strategy

- **RDS**: 
  - Automated daily backups
  - Manual snapshots before changes
  - Cross-region replication (manual setup)

- **Kubernetes State**:
  - Velero for cluster backups (recommended add-on)
  - Backup to S3 backups bucket

- **Infrastructure**:
  - Terraform state in S3 with versioning
  - DynamoDB for state locking

### Recovery Procedures

1. **Infrastructure**: `terraform apply` from state
2. **Database**: Restore from RDS snapshot
3. **Applications**: Redeploy from Git + ECR images
4. **Kubernetes Objects**: Restore from Velero backup

### RTO/RPO Targets

- **RTO** (Recovery Time Objective): < 1 hour
- **RPO** (Recovery Point Objective): < 15 minutes

## Cost Optimization

### Current Architecture

Estimated monthly cost: $250-350 (varies by usage)

- EKS Control Plane: ~$73/month
- EC2 Nodes (3x t3.medium): ~$75/month
- RDS (db.t3.medium Multi-AZ): ~$100/month
- NAT Gateways (2): ~$65/month
- Other (S3, ECR, Data Transfer): ~$20/month

### Optimization Strategies

1. **Spot Instances**: Use for non-critical workloads
2. **Right-sizing**: Monitor and adjust node sizes
3. **Reserved Instances**: Commit for production workloads
4. **Auto-scaling**: Scale down during off-hours
5. **Storage Lifecycle**: Move old data to cheaper tiers

## Future Enhancements

### Phase 2 (Recommended)

- [ ] AWS Load Balancer Controller
- [ ] External DNS
- [ ] Cert Manager
- [ ] Service Mesh (Istio/Linkerd)
- [ ] GitOps (ArgoCD/Flux)

### Phase 3 (Advanced)

- [ ] Multi-cluster federation
- [ ] Advanced monitoring (Prometheus/Grafana stack)
- [ ] Policy enforcement (OPA/Kyverno)
- [ ] Chaos engineering (Chaos Mesh)
- [ ] FinOps tooling (Kubecost)

## Compliance Considerations

This architecture supports compliance with:

- **SOC 2**: Encryption, access controls, audit logs
- **ISO 27001**: Security controls, monitoring
- **GDPR**: Data encryption, retention policies
- **HIPAA**: Encryption at rest/transit (if needed)

Additional configuration may be required for full compliance.
