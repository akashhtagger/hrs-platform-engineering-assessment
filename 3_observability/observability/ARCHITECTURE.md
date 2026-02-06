# Architecture Documentation

## System Architecture

### High-Level Overview

```
┌────────────────────────────────────────────────────────────────────────┐
│                        Kubernetes Cluster                              │
│                                                                        │
│  ┌─────────────────────────────────────────────────────────────────┐  │
│  │                     Application Workloads                       │  │
│  │  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────┐       │  │
│  │  │  Pod A   │  │  Pod B   │  │  Pod C   │  │  Pod D   │       │  │
│  │  │ (team-a) │  │ (team-a) │  │ (team-b) │  │ (team-b) │       │  │
│  │  └────┬─────┘  └────┬─────┘  └────┬─────┘  └────┬─────┘       │  │
│  │       │             │             │             │              │  │
│  │       └─────────────┴─────────────┴─────────────┘              │  │
│  │                          │                                      │  │
│  │                     OTLP (gRPC/HTTP)                           │  │
│  │                          │                                      │  │
│  └──────────────────────────┼──────────────────────────────────────┘  │
│                             ▼                                         │
│  ┌─────────────────────────────────────────────────────────────────┐  │
│  │            OTel Collector Deployment (Cluster-Wide)             │  │
│  │  ┌──────────────────┐              ┌──────────────────┐        │  │
│  │  │   Collector 1    │              │   Collector 2    │        │  │
│  │  │                  │              │                  │        │  │
│  │  │  • OTLP Receiver │              │  • OTLP Receiver │        │  │
│  │  │  • Prometheus    │              │  • Prometheus    │        │  │
│  │  │  • Processors    │              │  • Processors    │        │  │
│  │  │  • Batch         │              │  • Batch         │        │  │
│  │  └──────────────────┘              └──────────────────┘        │  │
│  └─────────────────────────────────────────────────────────────────┘  │
│                             │                                         │
│  ┌─────────────────────────────────────────────────────────────────┐  │
│  │         OTel Collector DaemonSet (Per-Node)                     │  │
│  │  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐          │  │
│  │  │ Collector 1  │  │ Collector 2  │  │ Collector 3  │          │  │
│  │  │ (Node 1)     │  │ (Node 2)     │  │ (Node 3)     │          │  │
│  │  │              │  │              │  │              │          │  │
│  │  │ • Kubeletstats│ │ • Kubeletstats│ │ • Kubeletstats│         │  │
│  │  │ • Hostmetrics│  │ • Hostmetrics│  │ • Hostmetrics│          │  │
│  │  │ • Filelog    │  │ • Filelog    │  │ • Filelog    │          │  │
│  │  │ • Processors │  │ • Processors │  │ • Processors │          │  │
│  │  └──────────────┘  └──────────────┘  └──────────────┘          │  │
│  └─────────────────────────────────────────────────────────────────┘  │
│                             │                                         │
└─────────────────────────────┼─────────────────────────────────────────┘
                              │
                         OTLP/gRPC
                          (TLS)
                              │
                              ▼
                    ┌──────────────────┐
                    │   New Relic      │
                    │   OTLP Endpoint  │
                    │                  │
                    │  • Metrics       │
                    │  • Traces        │
                    │  • Logs          │
                    └──────────────────┘
                              │
                              ▼
                    ┌──────────────────┐
                    │   New Relic One  │
                    │                  │
                    │  • Dashboards    │
                    │  • Alerts        │
                    │  • SLOs          │
                    └──────────────────┘
```

## Data Flow

### 1. Metrics Pipeline

```
Source                  Receiver              Processor                Exporter
─────────────────────────────────────────────────────────────────────────────

Kubernetes API    →  Prometheus Receiver  →  K8s Attributes      →  OTLP
Kubelet Stats     →  Kubeletstats Receiver→  Resource Detection  →  New Relic
Host Metrics      →  Hostmetrics Receiver →  Batch Processor     →
Application       →  OTLP Receiver        →  Memory Limiter      →
Prometheus        →  Prometheus Receiver  →  Filter              →
```

### 2. Traces Pipeline

```
Application       →  OTLP Receiver (gRPC) →  K8s Attributes      →  OTLP
Instrumented                               →  Resource Detection  →  New Relic
Services          →  OTLP Receiver (HTTP) →  Batch Processor     →
                                           →  Memory Limiter      →
```

### 3. Logs Pipeline

```
Container Logs    →  Filelog Receiver     →  K8s Attributes      →  OTLP
(/var/log/pods)                           →  Resource Detection  →  New Relic
Application Logs  →  OTLP Receiver        →  Transform           →
                                           →  Batch Processor     →
                                           →  Memory Limiter      →
```

## Component Responsibilities

### OTel Collector Deployment

**Purpose**: Cluster-wide telemetry collection and processing

**Responsibilities**:
- Receive application traces via OTLP
- Scrape Prometheus metrics from services
- Collect Kubernetes API server metrics
- Process and enrich telemetry data
- Export to New Relic

**Scaling**: Horizontal (2+ replicas for HA)

**Resources**:
- CPU: 200m request, 1000m limit
- Memory: 512Mi request, 2Gi limit

### OTel Collector DaemonSet

**Purpose**: Node-level telemetry collection

**Responsibilities**:
- Collect host metrics (CPU, memory, disk, network)
- Scrape kubelet stats (pod/container metrics)
- Collect container logs from `/var/log/pods`
- Node-level resource monitoring
- Export to New Relic

**Scaling**: One pod per node

**Resources**:
- CPU: 100m request, 500m limit
- Memory: 256Mi request, 1Gi limit

## Multi-Tenant Isolation

### Label-Based Isolation

```yaml
Pod Labels:
  tenant: team-a
  environment: prod
  platform: eks
  
Resource Attributes (added by k8sattributes processor):
  tenant: team-a
  environment: prod
  platform: eks
  k8s.namespace.name: team-a-prod
  k8s.deployment.name: api-service
```

### Query Isolation in New Relic

```nrql
SELECT * FROM Metric
WHERE cluster.name = 'production-eks-cluster'
AND tenant = 'team-a'
AND environment = 'prod'
```

### Dashboard Variables

```json
{
  "variables": [
    {
      "name": "tenant",
      "type": "nrql",
      "query": "SELECT uniques(tenant) FROM Metric"
    },
    {
      "name": "environment",
      "type": "enum",
      "values": ["prod", "staging", "dev"]
    }
  ]
}
```

## Security Model

### Authentication & Authorization

1. **ServiceAccount**: `otel-collector`
2. **ClusterRole**: Read-only access to K8s resources
3. **New Relic**: API key authentication via secret
4. **IRSA (AWS EKS)**: IAM role for service account

### Network Security

```
┌─────────────────┐
│  OTel Collector │
└────────┬────────┘
         │
         ├─→ Kubernetes API (TLS, ServiceAccount token)
         │
         ├─→ Kubelet (TLS, ServiceAccount token)
         │
         └─→ New Relic OTLP (TLS, API key)
```

### Data Encryption

- **In Transit**: TLS 1.2+ to New Relic
- **At Rest**: Kubernetes Secrets (base64 encoded)
- **Recommended**: AWS Secrets Manager / HashiCorp Vault

## High Availability

### Deployment HA

```yaml
replicas: 2  # Multiple collector instances

affinity:
  podAntiAffinity:  # Spread across nodes
    preferredDuringSchedulingIgnoredDuringExecution:
      - weight: 100
        podAffinityTerm:
          labelSelector:
            matchExpressions:
              - key: app
                operator: In
                values:
                  - otel-collector
          topologyKey: kubernetes.io/hostname
```

### DaemonSet Availability

- One collector per node
- Tolerations for all taints
- Survives node failures

### Data Loss Prevention

```yaml
exporters:
  otlp:
    retry_on_failure:
      enabled: true
      initial_interval: 5s
      max_interval: 30s
      max_elapsed_time: 300s
    sending_queue:
      enabled: true
      num_consumers: 10
      queue_size: 1000
```

## Performance Considerations

### Resource Utilization

**Deployment Collector**:
- Handles application traces and cluster-wide metrics
- Higher CPU for processing
- More memory for buffering

**DaemonSet Collector**:
- Lighter workload per collector
- Scales with number of nodes
- Consistent resource usage

### Batching Strategy

```yaml
batch:
  timeout: 10s          # Send every 10 seconds
  send_batch_size: 1024 # Or when 1024 items buffered
  send_batch_max_size: 2048
```

**Trade-offs**:
- Larger batches: Better throughput, higher latency
- Smaller batches: Lower latency, more requests

### Memory Management

```yaml
memory_limiter:
  check_interval: 1s
  limit_percentage: 80    # Use 80% of limit
  spike_limit_percentage: 25  # Allow 25% spike
```

**Behavior**:
- Monitors collector memory usage
- Drops data if limit exceeded
- Prevents OOM kills

## Failure Modes

### Collector Deployment Failure

**Impact**: No cluster-wide metrics or application traces

**Mitigation**:
- Multiple replicas (2+)
- Readiness/liveness probes
- Auto-restart on failure

### Collector DaemonSet Failure

**Impact**: Missing node/pod metrics for affected node

**Mitigation**:
- Independent pods per node
- Automatic restart
- Partial data loss only

### Network Failure to New Relic

**Impact**: Telemetry buffered locally

**Mitigation**:
- Retry logic with backoff
- Persistent queue (up to queue_size)
- Data dropped if queue full

### Kubernetes API Unavailability

**Impact**: Missing K8s metadata enrichment

**Mitigation**:
- Graceful degradation
- Data still collected, just less enriched
- Metadata added when API available

## Capacity Planning

### Estimating Resource Needs

**Metrics Volume**:
```
Nodes: 10
Pods per node: 30
Metrics per pod: 20
Collection interval: 30s

Total metrics/min = 10 * 30 * 20 * 2 = 12,000 metrics/min
```

**Collector Resources**:
```
Light load (<10k metrics/min): 200m CPU, 512Mi RAM
Medium load (10-50k): 500m CPU, 1Gi RAM
Heavy load (50k+): 1000m CPU, 2Gi RAM
```

### Scaling Guidelines

**Horizontal Scaling**:
- Add deployment replicas when CPU > 70%
- Each replica can handle ~20k metrics/min

**Vertical Scaling**:
- Increase memory if memory_limiter activating
- Increase CPU if processing lag increases

## Monitoring the Monitoring

### Self-Observability Metrics

```nrql
-- Collector Health
SELECT latest(up) FROM Metric
WHERE service.name = 'otel-collector'
FACET k8s.pod.name

-- Data Throughput
SELECT rate(sum(otelcol_exporter_sent_metric_points), 1 minute)
FROM Metric
TIMESERIES

-- Drop Rate
SELECT rate(sum(otelcol_processor_dropped_metric_points), 1 minute)
FROM Metric
TIMESERIES

-- Queue Size
SELECT average(otelcol_exporter_queue_size)
FROM Metric
TIMESERIES
```

### Health Checks

```bash
# Health endpoint
curl http://collector:13133

# Metrics endpoint
curl http://collector:8888/metrics

# Zpages (debug)
curl http://collector:55679/debug/tracez
```

## Disaster Recovery

### Backup Strategy

**Configuration**:
- Store manifests in Git
- Version control ConfigMaps
- Document custom changes

**Secrets**:
- Store in vault system
- Rotate license keys regularly
- Have backup keys ready

### Recovery Procedures

1. **Collector Failure**: Auto-recovers via Kubernetes
2. **Configuration Loss**: Restore from Git
3. **Secret Loss**: Recreate from vault
4. **Cluster Rebuild**: Redeploy entire stack

### Data Loss Scenarios

- Collector crashes: Data in queue lost
- Network outage: Data queued up to limit
- Persistent outage: Data dropped after queue full

**Prevention**: Over-provision queue size for expected outage duration
