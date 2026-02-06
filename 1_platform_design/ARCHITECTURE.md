# Platform Architecture – Multi-Tenant EKS Platform

## Overview

This platform is designed to support **20+ engineering teams** with scalability to **50+ teams**.

It is built on **Amazon EKS** using a **pooled multi-tenancy model** with Kubernetes namespace isolation, enabling secure workload separation while maintaining high resource utilization and operational efficiency.

---

## Architecture Diagram

The complete architecture diagram is available via Draw.io:

**Draw.io Link:**
https://drive.google.com/file/d/1FwZnsJDX4D-zbG1zyVuMJIoNqfXTYqf5/view?usp=sharing

**Exported File:**
`multi-tenant-eks-platform-architecture.png`

> The diagram illustrates networking, CI/CD, platform services, multi-tenancy boundaries, security integrations, storage systems, and observability pipelines.

---

## Key Components

* **AWS VPC (Multi-AZ)** – Isolated networking across Availability Zones
* **Amazon EKS** – Managed Kubernetes control plane
* **Managed Node Groups** – Auto-scaling worker compute
* **GitHub Actions + ArgoCD** – CI/CD & GitOps deployment
* **Amazon ECR** – Container registry
* **Amazon RDS & S3** – Persistent storage & artifacts
* **OpenTelemetry + New Relic** – Observability stack

---

## Multi-Tenancy Model

Isolation is enforced using Kubernetes-native constructs:

* **Namespaces** – Tenant workload separation
* **RBAC** – Access control per team
* **Network Policies** – East-west traffic isolation
* **Resource Quotas** – CPU & memory governance

This pooled tenancy model enables efficient scaling while maintaining security boundaries.

---

## Scalability

The platform is designed for horizontal growth:

* **Cluster Autoscaler** – Node scaling
* **Horizontal Pod Autoscaler** – Workload scaling
* **Multi-AZ Node Groups** – High availability
* **Namespace onboarding** – Rapid tenant expansion

Supports growth from 20 → 50+ teams seamlessly.

---

## Security

Security is implemented at multiple layers:

* **IAM Roles** – Infrastructure permissions
* **IRSA** – Pod-level AWS access
* **KMS Encryption** – Data protection
* **AWS Secrets Manager** – Secret lifecycle management

