# Service Level Indicators (SLIs) and Service Level Objectives (SLOs)

This document defines production-ready SLIs and SLOs for Kubernetes platform and applications.

## SLO Framework

SLOs are defined using the following structure:
- **SLI**: What we measure
- **SLO**: Target percentage
- **Error Budget**: Allowed failure percentage
- **Measurement Window**: Time period for evaluation

---

## 1. Platform SLOs

### 1.1 Cluster Availability

```yaml
slo:
  name: cluster-availability
  description: Kubernetes API server availability
  
  sli:
    type: availability
    query: |
      SELECT percentage(
        count(*), 
        WHERE kube_apiserver_up = 1
      ) as 'availability'
      FROM Metric
      WHERE cluster.name = 'production-eks-cluster'
    
  objective:
    target: 99.9
    window: 30d
    
  error_budget:
    allowed_downtime: 43m
    calculation: (100 - 99.9) * 30 * 24 * 60 = 43.2 minutes
```

### 1.2 Node Availability

```yaml
slo:
  name: node-availability
  description: Percentage of nodes in Ready state
  
  sli:
    type: availability
    query: |
      SELECT percentage(
        count(*),
        WHERE kube_node_status_condition{condition="Ready",status="true"} = 1
      ) as 'availability'
      FROM Metric
      WHERE cluster.name = 'production-eks-cluster'
    
  objective:
    target: 99.5
    window: 30d
    
  error_budget:
    allowed_downtime: 3h 36m
```

### 1.3 Pod Schedule Success Rate

```yaml
slo:
  name: pod-schedule-success
  description: Percentage of pods successfully scheduled
  
  sli:
    type: success_rate
    query: |
      SELECT filter(count(*), WHERE pod.status.phase = 'Running') / count(*) * 100
      FROM Metric
      WHERE cluster.name = 'production-eks-cluster'
    
  objective:
    target: 99.0
    window: 7d
    
  error_budget:
    allowed_failures: 1%
```

---

## 2. Application SLOs

### 2.1 Service Availability

```yaml
slo:
  name: service-availability
  description: Application uptime based on successful requests
  
  sli:
    type: availability
    query: |
      SELECT percentage(
        count(*),
        WHERE http.status_code < 500
      ) as 'availability'
      FROM Span
      WHERE service.name = '{{service}}'
      AND tenant = '{{tenant}}'
    
  objective:
    target: 99.9
    window: 30d
    
  error_budget:
    total_requests: 10000000
    allowed_errors: 10000
    calculation: 10000000 * (100 - 99.9) / 100 = 10,000
```

### 2.2 Request Latency (p95)

```yaml
slo:
  name: request-latency-p95
  description: 95th percentile request latency
  
  sli:
    type: latency
    query: |
      SELECT percentile(duration.ms, 95) as 'p95_latency'
      FROM Span
      WHERE service.name = '{{service}}'
      AND tenant = '{{tenant}}'
    
  objective:
    target: 200
    unit: milliseconds
    window: 30d
    compliance: 99.0
    
  threshold:
    warning: 150ms
    critical: 200ms
```

### 2.3 Request Latency (p99)

```yaml
slo:
  name: request-latency-p99
  description: 99th percentile request latency
  
  sli:
    type: latency
    query: |
      SELECT percentile(duration.ms, 99) as 'p99_latency'
      FROM Span
      WHERE service.name = '{{service}}'
      AND tenant = '{{tenant}}'
    
  objective:
    target: 500
    unit: milliseconds
    window: 30d
    compliance: 99.0
```

### 2.4 Error Rate

```yaml
slo:
  name: error-rate
  description: Percentage of failed requests
  
  sli:
    type: error_rate
    query: |
      SELECT filter(count(*), WHERE error = true) / count(*) * 100
      FROM Span
      WHERE service.name = '{{service}}'
      AND tenant = '{{tenant}}'
    
  objective:
    target: 1.0
    comparison: less_than
    window: 30d
    
  error_budget:
    allowed_error_rate: 1%
    example_calculation:
      total_requests: 1000000
      allowed_errors: 10000
```

---

## 3. Infrastructure SLOs

### 3.1 Node CPU Utilization

```yaml
slo:
  name: node-cpu-utilization
  description: Node CPU usage threshold
  
  sli:
    type: resource_utilization
    query: |
      SELECT average(system.cpu.utilization) * 100 as 'cpu_usage'
      FROM Metric
      WHERE cluster.name = 'production-eks-cluster'
      FACET k8s.node.name
    
  objective:
    target: 80
    comparison: less_than
    window: 24h
    compliance: 95.0
    
  thresholds:
    warning: 70%
    critical: 85%
```

### 3.2 Node Memory Utilization

```yaml
slo:
  name: node-memory-utilization
  description: Node memory usage threshold
  
  sli:
    type: resource_utilization
    query: |
      SELECT average(system.memory.utilization) * 100 as 'memory_usage'
      FROM Metric
      WHERE cluster.name = 'production-eks-cluster'
      FACET k8s.node.name
    
  objective:
    target: 85
    comparison: less_than
    window: 24h
    compliance: 95.0
    
  thresholds:
    warning: 75%
    critical: 90%
```

### 3.3 Disk Utilization

```yaml
slo:
  name: disk-utilization
  description: Disk usage threshold
  
  sli:
    type: resource_utilization
    query: |
      SELECT average(system.filesystem.utilization) * 100 as 'disk_usage'
      FROM Metric
      WHERE cluster.name = 'production-eks-cluster'
      AND device NOT LIKE '/dev/loop%'
      FACET k8s.node.name, device
    
  objective:
    target: 85
    comparison: less_than
    window: 24h
    compliance: 99.0
    
  thresholds:
    warning: 80%
    critical: 90%
```

---

## 4. Data Pipeline SLOs

### 4.1 Telemetry Data Loss

```yaml
slo:
  name: telemetry-data-loss
  description: Percentage of telemetry data successfully ingested
  
  sli:
    type: data_quality
    query: |
      SELECT filter(count(*), WHERE otelcol_exporter_sent_metric_points > 0) / 
             count(*) * 100
      FROM Metric
      WHERE service.name = 'otel-collector'
    
  objective:
    target: 99.5
    window: 7d
    
  error_budget:
    allowed_loss: 0.5%
```

### 4.2 Telemetry Ingestion Latency

```yaml
slo:
  name: telemetry-ingestion-latency
  description: End-to-end latency from collection to ingestion
  
  sli:
    type: latency
    query: |
      SELECT percentile(otelcol_exporter_send_latency_ms, 95) as 'p95_latency'
      FROM Metric
      WHERE service.name = 'otel-collector'
    
  objective:
    target: 10
    unit: seconds
    window: 24h
    compliance: 99.0
```

---

## 5. CI/CD SLOs

### 5.1 Deployment Success Rate

```yaml
slo:
  name: deployment-success-rate
  description: Percentage of successful deployments
  
  sli:
    type: success_rate
    query: |
      SELECT filter(count(*), WHERE deployment.status = 'success') / 
             count(*) * 100
      FROM Log
      WHERE message LIKE '%deployment%'
    
  objective:
    target: 95.0
    window: 30d
    
  error_budget:
    calculation:
      total_deployments: 100
      allowed_failures: 5
```

### 5.2 Mean Time to Recovery (MTTR)

```yaml
slo:
  name: mean-time-to-recovery
  description: Average time to recover from incidents
  
  sli:
    type: duration
    query: |
      SELECT average(recovery.duration) / 3600 as 'mttr_hours'
      FROM Metric
      WHERE cluster.name = 'production-eks-cluster'
    
  objective:
    target: 1
    unit: hours
    window: 30d
    comparison: less_than
```

### 5.3 Change Failure Rate

```yaml
slo:
  name: change-failure-rate
  description: Percentage of changes causing incidents
  
  sli:
    type: failure_rate
    query: |
      SELECT filter(count(*), WHERE deployment.caused_incident = true) / 
             count(*) * 100
      FROM Metric
    
  objective:
    target: 15.0
    comparison: less_than
    window: 30d
```

---

## SLO Monitoring in New Relic

### Creating SLO in New Relic UI

1. Navigate to: **One > Service Levels**
2. Click **Create a service level**
3. Select entity type: **Service** or **Infrastructure**
4. Define SLI query (NRQL)
5. Set objective percentage and time window
6. Configure alerts

### Example SLO Configuration (API)

```graphql
mutation {
  serviceLevelCreate(
    accountId: YOUR_ACCOUNT_ID,
    serviceLevelInput: {
      entityGuid: "ENTITY_GUID",
      name: "Request Latency p95",
      description: "95th percentile latency < 200ms",
      indicators: [{
        name: "latency_p95",
        nrql: {
          query: "SELECT percentile(duration.ms, 95) FROM Span WHERE service.name = 'api-service'"
        }
      }],
      objectives: [{
        target: 99.0,
        timeWindow: {
          rolling: {
            count: 30,
            unit: DAY
          }
        }
      }]
    }
  ) {
    guid
    name
  }
}
```

---

## Error Budget Alerting

Create alerts when error budget is consumed:

```nrql
SELECT percentage(
  filter(count(*), WHERE http.status_code < 500),
  count(*)
) as 'availability'
FROM Span
WHERE service.name = 'api-service'
SINCE 1 hour ago
```

**Alert Conditions**:
- Warning: Error budget < 20% remaining
- Critical: Error budget < 10% remaining
- Page: Error budget < 5% remaining

---

## SLO Reporting

### Weekly SLO Report Query

```nrql
SELECT 
  filter(count(*), WHERE http.status_code < 500) / count(*) * 100 as 'Availability',
  percentile(duration.ms, 95) as 'p95 Latency',
  percentile(duration.ms, 99) as 'p99 Latency',
  filter(count(*), WHERE error = true) / count(*) * 100 as 'Error Rate'
FROM Span
WHERE service.name = 'api-service'
AND tenant = 'team-a'
SINCE 1 week ago
COMPARE WITH 1 week ago
```

### Monthly SLO Compliance

```nrql
SELECT 
  percentage(
    filter(count(*), WHERE percentile(duration.ms, 95) < 200),
    count(*)
  ) as 'SLO Compliance %'
FROM Span
WHERE service.name = 'api-service'
SINCE 30 days ago
TIMESERIES 1 day
```

---

## Best Practices

1. **Start Simple**: Begin with availability and latency SLOs
2. **Set Realistic Targets**: Based on historical performance
3. **Review Regularly**: Adjust targets quarterly based on business needs
4. **Use Error Budgets**: Balance reliability with velocity
5. **Automate Alerting**: Alert on error budget consumption, not individual violations
6. **Multi-Window SLOs**: Use both short (7d) and long (30d) windows
7. **Document Dependencies**: Map SLOs to business impact
8. **Review Post-Incidents**: Adjust SLOs based on learnings

---

## References

- Google SRE Book: https://sre.google/sre-book/service-level-objectives/
- New Relic SLM Guide: https://docs.newrelic.com/docs/service-level-management/intro-slm/
- SLO Workshop: https://www.usenix.org/conference/srecon19emea/presentation/garcia
