# 🚀 Quick Start Guide

Production-ready OpenTelemetry + New Relic observability for Kubernetes.

## ⚡ 5-Minute Setup

### Prerequisites
- Kubernetes cluster (EKS, GKE, AKS, or any K8s)
- `kubectl` configured
- New Relic account ([Sign up free](https://newrelic.com/signup))

### Step 1: Get New Relic License Key

1. Log in to [New Relic](https://one.newrelic.com)
2. Go to **Account Settings** → **API Keys**
3. Copy your **License Key** (INGEST - LICENSE)

### Step 2: Deploy in 5 Commands

```bash
# 1. Create namespace
kubectl apply -f otel/00-namespace.yaml

# 2. Create secret with your license key
kubectl create secret generic newrelic-license-key \
  --from-literal=license-key='YOUR_LICENSE_KEY_HERE' \
  --namespace observability

# 3. Deploy RBAC
kubectl apply -f otel/01-serviceaccount.yaml
kubectl apply -f otel/02-rbac.yaml

# 4. Deploy configuration
kubectl apply -f otel/03-configmap.yaml

# 5. Deploy collectors
kubectl apply -f otel/04-collector-deployment.yaml
kubectl apply -f otel/05-collector-daemonset.yaml
```

### Step 3: Verify

```bash
# Check pods are running
kubectl get pods -n observability

# Expected output:
# NAME                                       READY   STATUS    RESTARTS   AGE
# otel-collector-deployment-xxxxx-xxxxx     1/1     Running   0          1m
# otel-collector-deployment-xxxxx-xxxxx     1/1     Running   0          1m
# otel-collector-daemonset-xxxxx            1/1     Running   0          1m
# otel-collector-daemonset-xxxxx            1/1     Running   0          1m
```

### Step 4: View Data in New Relic

1. Open [New Relic One](https://one.newrelic.com)
2. Navigate to **Explorer** → **Kubernetes**
3. Select your cluster
4. View metrics, logs, and traces!

## 📊 What Gets Collected?

### ✅ Automatically Collected

- **Node Metrics**: CPU, Memory, Disk, Network
- **Pod Metrics**: Resource usage, restarts, status
- **Container Metrics**: Per-container resource consumption
- **Kubernetes Events**: Deployments, scaling, failures
- **Application Traces**: When apps send OTLP data
- **Logs**: Container logs from all pods

### 🎯 Application Instrumentation (Optional)

Add to your application pods:

```yaml
env:
  - name: OTEL_EXPORTER_OTLP_ENDPOINT
    value: "http://otel-collector.observability.svc.cluster.local:4317"
  - name: OTEL_SERVICE_NAME
    value: "your-app-name"
  - name: OTEL_RESOURCE_ATTRIBUTES
    value: "tenant=team-a,environment=prod"
```

## 🏷️ Multi-Tenant Setup

Add labels to your pods for tenant isolation:

```yaml
metadata:
  labels:
    tenant: team-a
    environment: prod
    platform: eks
```

Query in New Relic:

```nrql
SELECT * FROM Metric
WHERE tenant = 'team-a'
AND environment = 'prod'
```

## 📈 Create Dashboards

See `dashboards/dashboard-definitions.md` for ready-to-use NRQL queries:

- Platform Dashboard (nodes, cluster health)
- Namespace Dashboard (pods, deployments)
- Application Dashboard (latency, errors, throughput)
- CI/CD Dashboard (deployment metrics)

## 🚨 Set Up Alerts

See `alerts/alert-policies.yaml` for production alert policies:

- High CPU/Memory usage
- Pod crash loops
- Deployment failures
- Error rate spikes
- SLO breaches

## 📚 Documentation

- **README.md**: Overview and quick reference
- **docs/ARCHITECTURE.md**: System design and data flow
- **docs/MULTI-TENANT.md**: Multi-tenancy guide
- **newrelic/02-exporter-config.md**: Integration details
- **dashboards/sli-slo-definitions.md**: SLO specifications

## 🔧 Common Customizations

### Change Collection Interval

Edit `otel/03-configmap.yaml`:

```yaml
kubeletstats:
  collection_interval: 30s  # Change to 60s for less data
```

### Adjust Resource Limits

Edit deployment/daemonset YAML:

```yaml
resources:
  limits:
    cpu: 2000m      # Increase for heavy load
    memory: 4Gi
```

### Add Filtering

Edit `otel/03-configmap.yaml`:

```yaml
processors:
  filter:
    metrics:
      exclude:
        match_type: regexp
        metric_names:
          - ".*debug.*"
```

## 🔍 Troubleshooting

### No data in New Relic?

```bash
# Check collector logs
kubectl logs -n observability -l app=otel-collector --tail=50

# Check health
kubectl port-forward -n observability svc/otel-collector 13133:13133
curl http://localhost:13133
```

### License key error?

```bash
# Verify secret
kubectl get secret -n observability newrelic-license-key -o yaml

# Recreate if needed
kubectl delete secret -n observability newrelic-license-key
kubectl create secret generic newrelic-license-key \
  --from-literal=license-key='YOUR_CORRECT_KEY' \
  --namespace observability

# Restart collectors
kubectl rollout restart deployment -n observability otel-collector-deployment
kubectl rollout restart daemonset -n observability otel-collector-daemonset
```

### High memory usage?

Adjust memory limiter in `otel/03-configmap.yaml`:

```yaml
memory_limiter:
  limit_percentage: 80
  spike_limit_percentage: 25
```

## 🎓 Next Steps

1. **Review Architecture**: Read `docs/ARCHITECTURE.md`
2. **Set Up Multi-Tenancy**: Follow `docs/MULTI-TENANT.md`
3. **Create Dashboards**: Use queries from `dashboards/dashboard-definitions.md`
4. **Configure Alerts**: Apply `alerts/alert-policies.yaml`
5. **Define SLOs**: Implement from `dashboards/sli-slo-definitions.md`

## 💡 Pro Tips

- Start with default settings, tune based on actual usage
- Use multi-tenant labels from day one
- Create dashboards before alerts
- Monitor the collector itself (self-observability)
- Version control all configuration changes

## 🆘 Need Help?

- New Relic Docs: https://docs.newrelic.com/docs/more-integrations/open-source-telemetry-integrations/opentelemetry/
- OpenTelemetry Docs: https://opentelemetry.io/docs/collector/
- Troubleshooting: `newrelic/02-exporter-config.md`

## 🧹 Cleanup

To remove everything:

```bash
kubectl delete namespace observability
```

---

**Built with ❤️ for production Kubernetes observability**
