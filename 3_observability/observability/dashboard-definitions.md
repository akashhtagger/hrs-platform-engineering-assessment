# New Relic Dashboard Definitions

This document provides the dashboard designs and NRQL queries for creating comprehensive observability dashboards in New Relic.

## Dashboard Architecture

All dashboards use the following multi-tenant filtering approach:

```nrql
WHERE cluster.name = 'production-eks-cluster' 
AND tenant = '{{tenant}}' 
AND environment = '{{environment}}'
```

## 1. Platform Dashboard

**Purpose**: Overall Kubernetes cluster health and resource utilization

### Widgets

#### 1.1 Cluster Overview
```nrql
-- Total Nodes
SELECT uniqueCount(k8s.node.name) as 'Total Nodes'
FROM Metric
WHERE cluster.name = 'production-eks-cluster'
SINCE 5 minutes ago

-- Total Pods
SELECT uniqueCount(k8s.pod.name) as 'Total Pods'
FROM Metric
WHERE cluster.name = 'production-eks-cluster'
SINCE 5 minutes ago

-- Total Namespaces
SELECT uniqueCount(k8s.namespace.name) as 'Total Namespaces'
FROM Metric
WHERE cluster.name = 'production-eks-cluster'
SINCE 5 minutes ago
```

#### 1.2 Node CPU Utilization
```nrql
SELECT average(system.cpu.utilization) * 100 as 'CPU %'
FROM Metric
WHERE cluster.name = 'production-eks-cluster'
FACET k8s.node.name
TIMESERIES AUTO
SINCE 1 hour ago
```

#### 1.3 Node Memory Utilization
```nrql
SELECT average(system.memory.utilization) * 100 as 'Memory %'
FROM Metric
WHERE cluster.name = 'production-eks-cluster'
FACET k8s.node.name
TIMESERIES AUTO
SINCE 1 hour ago
```

#### 1.4 Disk Utilization by Node
```nrql
SELECT average(system.filesystem.utilization) * 100 as 'Disk %'
FROM Metric
WHERE cluster.name = 'production-eks-cluster'
AND device NOT LIKE '/dev/loop%'
FACET k8s.node.name, device
TIMESERIES AUTO
SINCE 1 hour ago
```

#### 1.5 Network Traffic
```nrql
-- Inbound Traffic
SELECT rate(sum(system.network.io), 1 second) / 1024 / 1024 as 'MB/s'
FROM Metric
WHERE cluster.name = 'production-eks-cluster'
AND direction = 'receive'
FACET k8s.node.name
TIMESERIES AUTO
SINCE 1 hour ago

-- Outbound Traffic
SELECT rate(sum(system.network.io), 1 second) / 1024 / 1024 as 'MB/s'
FROM Metric
WHERE cluster.name = 'production-eks-cluster'
AND direction = 'transmit'
FACET k8s.node.name
TIMESERIES AUTO
SINCE 1 hour ago
```

---

## 2. Namespace Dashboard

**Purpose**: Per-namespace resource consumption and pod health

### Widgets

#### 2.1 Pod Count by Deployment
```nrql
SELECT uniqueCount(k8s.pod.name) as 'Pods'
FROM Metric
WHERE cluster.name = 'production-eks-cluster'
AND k8s.namespace.name = '{{namespace}}'
FACET k8s.deployment.name
TIMESERIES AUTO
SINCE 1 hour ago
```

#### 2.2 Pod Restart Count
```nrql
SELECT latest(kube_pod_container_status_restarts_total) as 'Restarts'
FROM Metric
WHERE cluster.name = 'production-eks-cluster'
AND k8s.namespace.name = '{{namespace}}'
FACET k8s.pod.name
LIMIT 20
SINCE 1 hour ago
```

#### 2.3 Replica Status
```nrql
SELECT latest(kube_deployment_status_replicas_available) as 'Available',
       latest(kube_deployment_status_replicas_unavailable) as 'Unavailable',
       latest(kube_deployment_spec_replicas) as 'Desired'
FROM Metric
WHERE cluster.name = 'production-eks-cluster'
AND k8s.namespace.name = '{{namespace}}'
FACET k8s.deployment.name
SINCE 5 minutes ago
```

---

## 3. Application Dashboard

**Purpose**: Application performance metrics (RED - Rate, Errors, Duration)

### Widgets

#### 3.1 Request Rate
```nrql
SELECT rate(count(*), 1 minute) as 'Requests/min'
FROM Span
WHERE cluster.name = 'production-eks-cluster'
AND service.name = '{{service}}'
AND tenant = '{{tenant}}'
TIMESERIES AUTO
SINCE 1 hour ago
```

#### 3.2 Request Latency (Percentiles)
```nrql
SELECT percentile(duration.ms, 50, 95, 99) as 'Latency'
FROM Span
WHERE cluster.name = 'production-eks-cluster'
AND service.name = '{{service}}'
AND tenant = '{{tenant}}'
TIMESERIES AUTO
SINCE 1 hour ago
```

#### 3.3 Error Rate
```nrql
SELECT filter(count(*), WHERE error = true) / count(*) * 100 as 'Error %'
FROM Span
WHERE cluster.name = 'production-eks-cluster'
AND service.name = '{{service}}'
AND tenant = '{{tenant}}'
TIMESERIES AUTO
SINCE 1 hour ago
```

---

## 4. CI/CD Dashboard

**Purpose**: Deployment and release metrics

### Widgets

#### 4.1 Deployment Frequency
```nrql
SELECT count(*) as 'Deployments'
FROM Log
WHERE cluster.name = 'production-eks-cluster'
AND message LIKE '%deployment%created%'
FACET k8s.namespace.name
TIMESERIES 1 day
SINCE 1 month ago
```

#### 4.2 Failed Rollouts
```nrql
SELECT count(*) as 'Failed Deployments'
FROM Log
WHERE cluster.name = 'production-eks-cluster'
AND (message LIKE '%deployment%failed%' OR message LIKE '%rollout%failed%')
FACET k8s.namespace.name, k8s.deployment.name
SINCE 1 week ago
```

#### 4.3 Rollback Count
```nrql
SELECT count(*) as 'Rollbacks'
FROM Log
WHERE cluster.name = 'production-eks-cluster'
AND message LIKE '%rollback%'
FACET k8s.namespace.name
TIMESERIES 1 day
SINCE 1 month ago
```

---

## Multi-Tenant Filtering

Define these variables in New Relic dashboard settings:

```json
{
  "variables": [
    {
      "name": "tenant",
      "type": "nrql",
      "query": "SELECT uniques(tenant) FROM Metric WHERE cluster.name = 'production-eks-cluster'",
      "defaultValue": "team-a"
    },
    {
      "name": "environment",
      "type": "enum",
      "values": ["prod", "staging", "dev"],
      "defaultValue": "prod"
    }
  ]
}
```
