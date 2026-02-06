---
# New Relic OTLP Exporter Configuration
# This file documents the New Relic integration setup

## OTLP Endpoints

New Relic provides different OTLP endpoints based on your account region:

### US Region (Default)
- **Endpoint**: `https://otlp.nr-data.net:4317`
- **For EU accounts**: `https://otlp.eu01.nr-data.net:4317`

### Configuration in OTel Collector

The OTLP exporter is configured in the ConfigMap with the following settings:

```yaml
exporters:
  otlp:
    endpoint: https://otlp.nr-data.net:4317
    headers:
      api-key: ${env:NEW_RELIC_LICENSE_KEY}
    tls:
      insecure: false
    compression: gzip
    timeout: 30s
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

## Authentication

New Relic uses a license key for authentication. The key should be:

1. Obtained from New Relic UI: One > API Keys
2. Stored in Kubernetes Secret
3. Referenced as environment variable in collector pods

## Data Types Supported

New Relic accepts all three telemetry types via OTLP:

- **Metrics**: Time-series data from applications and infrastructure
- **Traces**: Distributed tracing data
- **Logs**: Application and system logs

## Resource Attributes

The following resource attributes are automatically added by the collector:

- `cluster.name`: Kubernetes cluster identifier
- `deployment.environment`: Environment (prod, staging, dev)
- `k8s.namespace.name`: Kubernetes namespace
- `k8s.pod.name`: Pod name
- `k8s.deployment.name`: Deployment name
- `tenant`: Multi-tenant identifier
- `environment`: Environment label
- `platform`: Platform identifier (e.g., eks)

## Verification

After deployment, verify data is flowing to New Relic:

1. Navigate to New Relic One
2. Go to Explorer > Kubernetes
3. Select your cluster
4. Check for incoming metrics, traces, and logs

## Troubleshooting

### Common Issues

1. **No data appearing in New Relic**
   - Verify license key is correct
   - Check collector logs: `kubectl logs -n observability -l app=otel-collector`
   - Ensure network connectivity to otlp.nr-data.net

2. **High memory usage**
   - Adjust memory_limiter processor settings
   - Reduce batch size
   - Filter out unnecessary metrics

3. **Missing Kubernetes metadata**
   - Verify RBAC permissions are correct
   - Check k8sattributes processor configuration
   - Ensure ServiceAccount is properly bound

### Useful Commands

```bash
# Check collector logs
kubectl logs -n observability deployment/otel-collector-deployment -f

# Check collector metrics endpoint
kubectl port-forward -n observability svc/otel-collector 8888:8888
curl http://localhost:8888/metrics

# Check health endpoint
kubectl port-forward -n observability svc/otel-collector 13133:13133
curl http://localhost:13133
```

## Performance Tuning

### For High-Volume Environments

Adjust these settings in the ConfigMap:

```yaml
processors:
  batch:
    timeout: 5s  # Reduce from 10s
    send_batch_size: 2048  # Increase from 1024
    send_batch_max_size: 4096  # Increase from 2048

exporters:
  otlp:
    sending_queue:
      num_consumers: 20  # Increase from 10
      queue_size: 2000  # Increase from 1000
```

### Resource Allocation

Scale deployment replicas based on load:

```bash
kubectl scale deployment -n observability otel-collector-deployment --replicas=3
```

## Security Considerations

1. **TLS Encryption**: Always enabled for New Relic endpoint
2. **Secret Management**: Use AWS Secrets Manager or HashiCorp Vault in production
3. **RBAC**: Minimal permissions granted to collector ServiceAccount
4. **Network Policies**: Restrict egress to New Relic endpoints only

## Cost Optimization

1. Use sampling for high-volume traces
2. Filter out debug-level logs in production
3. Adjust collection intervals based on requirements
4. Use tail-based sampling for traces

## Support

- New Relic Documentation: https://docs.newrelic.com/docs/more-integrations/open-source-telemetry-integrations/opentelemetry/opentelemetry-introduction/
- OpenTelemetry Collector: https://opentelemetry.io/docs/collector/
- Troubleshooting Guide: https://docs.newrelic.com/docs/more-integrations/open-source-telemetry-integrations/opentelemetry/opentelemetry-troubleshooting/
