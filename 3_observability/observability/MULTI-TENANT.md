# Multi-Tenant Observability Guide

This guide explains how to implement tenant isolation and multi-tenancy in your observability stack.

## Overview

Multi-tenant observability allows multiple teams to share the same Kubernetes cluster and observability infrastructure while maintaining data isolation and independent views.

## Tenant Isolation Model

### Label-Based Isolation

Each tenant is identified by labels applied to Kubernetes resources:

```yaml
metadata:
  labels:
    tenant: team-a
    environment: prod
    platform: eks
    cost-center: engineering
```

### How It Works

```
Application Pod → OTel Collector → K8s Attributes Processor → Resource Attributes → New Relic

Pod Labels:                       Extracted as:
  tenant: team-a          →         resource.tenant = "team-a"
  environment: prod       →         resource.environment = "prod"
  platform: eks           →         resource.platform = "eks"
```

## Implementation Steps

### Step 1: Define Tenant Labels

Create a labeling standard for your organization:

```yaml
# Required labels
tenant: <team-identifier>          # e.g., team-a, team-b, platform
environment: <env-name>            # e.g., prod, staging, dev
platform: <platform-type>          # e.g., eks, gke, aks

# Optional labels
cost-center: <department>          # e.g., engineering, sales
business-unit: <unit-name>         # e.g., growth, infrastructure
owner: <team-email>                # e.g., team-a@company.com
```

### Step 2: Apply Labels to Namespaces

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: team-a-prod
  labels:
    tenant: team-a
    environment: prod
    platform: eks
    cost-center: engineering
```

### Step 3: Apply Labels to Workloads

#### Deployment Example

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api-service
  namespace: team-a-prod
  labels:
    tenant: team-a
    environment: prod
    platform: eks
    app: api-service
    version: v1.0.0
spec:
  template:
    metadata:
      labels:
        tenant: team-a
        environment: prod
        platform: eks
        app: api-service
        version: v1.0.0
    spec:
      containers:
        - name: app
          image: api-service:v1.0.0
          env:
            # Application sends telemetry to OTel Collector
            - name: OTEL_EXPORTER_OTLP_ENDPOINT
              value: "http://otel-collector.observability.svc.cluster.local:4317"
            - name: OTEL_SERVICE_NAME
              value: "api-service"
            # These will be added as resource attributes
            - name: OTEL_RESOURCE_ATTRIBUTES
              value: "tenant=team-a,environment=prod,platform=eks"
```

### Step 4: Configure OTel Collector

The k8sattributes processor automatically extracts labels:

```yaml
processors:
  k8sattributes:
    extract:
      labels:
        - tag_name: tenant
          key: tenant
          from: pod
        - tag_name: environment
          key: environment
          from: pod
        - tag_name: platform
          key: platform
          from: pod
        - tag_name: cost-center
          key: cost-center
          from: namespace
```

This configuration is already present in the ConfigMap (`otel/03-configmap.yaml`).

## Querying Tenant Data

### In New Relic

#### Basic Tenant Filtering

```nrql
SELECT * FROM Metric
WHERE cluster.name = 'production-eks-cluster'
AND tenant = 'team-a'
SINCE 1 hour ago
```

#### Multi-Environment Query

```nrql
SELECT average(k8s.pod.cpu.utilization) * 100
FROM Metric
WHERE tenant = 'team-a'
FACET environment
TIMESERIES
SINCE 1 day ago
```

#### Cross-Tenant Comparison

```nrql
SELECT average(system.cpu.utilization) * 100 as 'CPU %'
FROM Metric
FACET tenant
TIMESERIES
SINCE 1 hour ago
```

## Dashboard Variables

### Define Tenant Variables

In New Relic dashboard settings:

```json
{
  "variables": [
    {
      "name": "tenant",
      "type": "nrql",
      "query": "SELECT uniques(tenant) FROM Metric WHERE cluster.name = 'production-eks-cluster'",
      "defaultValue": "team-a",
      "title": "Team"
    },
    {
      "name": "environment",
      "type": "enum",
      "values": ["prod", "staging", "dev"],
      "defaultValue": "prod",
      "title": "Environment"
    },
    {
      "name": "namespace",
      "type": "nrql",
      "query": "SELECT uniques(k8s.namespace.name) FROM Metric WHERE tenant = {{tenant}} AND environment = {{environment}}",
      "defaultValue": "*",
      "title": "Namespace"
    }
  ]
}
```

### Use Variables in Queries

```nrql
SELECT average(k8s.pod.memory.working_set) / 1024 / 1024 as 'Memory MB'
FROM Metric
WHERE tenant = '{{tenant}}'
AND environment = '{{environment}}'
AND k8s.namespace.name LIKE '{{namespace}}'
FACET k8s.pod.name
TIMESERIES
SINCE 1 hour ago
```

## Access Control

### New Relic RBAC

Create tenant-specific user groups with filtered views:

```yaml
# Pseudo-configuration (done in New Relic UI)
User Group: Team A Engineers
  Default Filter: tenant = 'team-a'
  Dashboards: team-a-*
  Alerts: team-a-*
  
User Group: Platform Team
  Default Filter: none
  Dashboards: all
  Alerts: all
```

### Kubernetes RBAC

Restrict namespace access per team:

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: team-a-developer
  namespace: team-a-prod
rules:
  - apiGroups: [""]
    resources: ["pods", "pods/log"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["apps"]
    resources: ["deployments"]
    verbs: ["get", "list", "watch", "update", "patch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: team-a-developer-binding
  namespace: team-a-prod
subjects:
  - kind: Group
    name: team-a-developers
    apiGroup: rbac.authorization.k8s.io
roleRef:
  kind: Role
  name: team-a-developer
  apiGroup: rbac.authorization.k8s.io
```

## Cost Allocation

### Track Resource Usage by Tenant

```nrql
-- CPU Usage by Tenant
SELECT sum(k8s.pod.cpu.utilization)
FROM Metric
WHERE cluster.name = 'production-eks-cluster'
FACET tenant
SINCE 1 month ago

-- Memory Usage by Tenant
SELECT average(k8s.pod.memory.working_set) / 1024 / 1024 / 1024 as 'GB'
FROM Metric
FACET tenant
TIMESERIES 1 day
SINCE 1 month ago

-- Network Traffic by Tenant
SELECT rate(sum(k8s.pod.network.io), 1 hour) / 1024 / 1024 / 1024 as 'GB/hour'
FROM Metric
FACET tenant, direction
SINCE 1 month ago
```

### Cost Dashboard

Create a dedicated cost tracking dashboard:

```nrql
-- Total Pods by Tenant
SELECT uniqueCount(k8s.pod.name) as 'Pod Count'
FROM Metric
FACET tenant
SINCE 1 month ago

-- Average Pod Lifetime
SELECT average((now() - k8s.pod.start_time) / 3600 / 24) as 'Avg Age (days)'
FROM Metric
FACET tenant
SINCE 1 hour ago

-- Compute Hours (Pod Count * Hours)
SELECT sum(podCount * hours) as 'Compute Hours'
FROM (
  SELECT uniqueCount(k8s.pod.name) as podCount
  FROM Metric
  FACET tenant
  TIMESERIES 1 hour
)
SINCE 1 month ago
```

## Resource Quotas per Tenant

### Namespace Resource Quotas

```yaml
apiVersion: v1
kind: ResourceQuota
metadata:
  name: team-a-quota
  namespace: team-a-prod
spec:
  hard:
    requests.cpu: "50"
    requests.memory: "100Gi"
    limits.cpu: "100"
    limits.memory: "200Gi"
    pods: "100"
    services: "20"
    persistentvolumeclaims: "10"
```

### Monitor Quota Usage

```nrql
-- CPU Request vs Quota
SELECT sum(kube_pod_container_resource_requests{resource="cpu"}) as 'Requested',
       latest(kube_resourcequota{resource="requests.cpu",type="hard"}) as 'Quota'
FROM Metric
WHERE k8s.namespace.name LIKE 'team-a%'
FACET k8s.namespace.name

-- Memory Request vs Quota
SELECT sum(kube_pod_container_resource_requests{resource="memory"}) / 1024 / 1024 / 1024 as 'Requested GB',
       latest(kube_resourcequota{resource="requests.memory",type="hard"}) / 1024 / 1024 / 1024 as 'Quota GB'
FROM Metric
WHERE k8s.namespace.name LIKE 'team-a%'
FACET k8s.namespace.name
```

## Tenant-Specific SLOs

### Define SLOs per Tenant

```yaml
slo:
  name: team-a-api-availability
  description: Team A API service availability
  
  sli:
    query: |
      SELECT percentage(
        filter(count(*), WHERE http.status_code < 500),
        count(*)
      )
      FROM Span
      WHERE service.name = 'api-service'
      AND tenant = 'team-a'
      AND environment = 'prod'
  
  objective:
    target: 99.9
    window: 30d
```

### Alert on Tenant SLO Breach

```yaml
alert:
  name: team-a-slo-breach
  condition:
    nrql: |
      SELECT percentage(
        filter(count(*), WHERE http.status_code < 500),
        count(*)
      )
      FROM Span
      WHERE tenant = 'team-a'
      AND environment = 'prod'
    threshold:
      operator: below
      value: 99.5
      duration_minutes: 15
  notification:
    - slack-team-a-alerts
    - email-team-a-oncall
```

## Tenant Isolation Best Practices

### 1. Namespace Isolation

```
Tenant A:
  - team-a-prod
  - team-a-staging
  - team-a-dev

Tenant B:
  - team-b-prod
  - team-b-staging
  - team-b-dev
```

### 2. Label Consistency

Always apply the same set of labels:

```yaml
# ✅ Good
labels:
  tenant: team-a
  environment: prod
  platform: eks

# ❌ Bad (missing tenant label)
labels:
  environment: prod
  platform: eks
```

### 3. Application Instrumentation

Ensure applications set tenant attributes:

```python
# Python OpenTelemetry example
from opentelemetry import trace
from opentelemetry.sdk.resources import Resource

resource = Resource.create({
    "service.name": "api-service",
    "tenant": "team-a",
    "environment": "prod",
    "platform": "eks"
})

tracer_provider = TracerProvider(resource=resource)
```

### 4. Dashboard Organization

```
Platform Dashboards:
  - platform-overview
  - platform-nodes
  - platform-networking

Tenant Dashboards:
  - team-a-overview
  - team-a-applications
  - team-b-overview
  - team-b-applications
```

### 5. Alert Routing

Route alerts to tenant-specific channels:

```yaml
Team A Alerts → #team-a-alerts (Slack)
Team B Alerts → #team-b-alerts (Slack)
Platform Alerts → #platform-alerts (Slack) + PagerDuty
```

## Example: Multi-Tenant Setup

### Team A Configuration

```yaml
# Namespace
apiVersion: v1
kind: Namespace
metadata:
  name: team-a-prod
  labels:
    tenant: team-a
    environment: prod
---
# Application
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api-service
  namespace: team-a-prod
  labels:
    tenant: team-a
    environment: prod
spec:
  template:
    metadata:
      labels:
        tenant: team-a
        environment: prod
        app: api-service
    spec:
      containers:
        - name: app
          env:
            - name: OTEL_RESOURCE_ATTRIBUTES
              value: "tenant=team-a,environment=prod"
```

### Query Team A Data

```nrql
-- Team A Dashboard
SELECT average(k8s.pod.cpu.utilization) * 100,
       average(k8s.pod.memory.working_set) / 1024 / 1024
FROM Metric
WHERE tenant = 'team-a'
AND environment = 'prod'
FACET k8s.pod.name
TIMESERIES
```

## Troubleshooting Multi-Tenancy

### Missing Tenant Data

**Issue**: Metrics not showing for a tenant

**Check**:
1. Verify labels are applied to pods:
   ```bash
   kubectl get pods -n team-a-prod --show-labels
   ```

2. Check if k8sattributes processor is extracting labels:
   ```bash
   kubectl logs -n observability -l app=otel-collector | grep k8sattributes
   ```

3. Query raw data in New Relic:
   ```nrql
   SELECT * FROM Metric LIMIT 1
   ```

### Incorrect Tenant Attribution

**Issue**: Data showing under wrong tenant

**Check**:
1. Verify label consistency across resources
2. Check for label inheritance issues
3. Review k8sattributes processor configuration

### Performance with Many Tenants

**Issue**: High cardinality causing performance issues

**Solutions**:
1. Use tenant label, not individual user IDs
2. Limit number of unique tenant values (< 100)
3. Consider hierarchical tenancy (business-unit → team)

## Advanced: Hierarchical Tenancy

For large organizations:

```yaml
labels:
  business-unit: engineering
  team: platform
  sub-team: observability
  environment: prod
```

Query by business unit:

```nrql
SELECT count(*) FROM Metric
WHERE business-unit = 'engineering'
FACET team
```

Query by team:

```nrql
SELECT count(*) FROM Metric
WHERE team = 'platform'
FACET sub-team
```
