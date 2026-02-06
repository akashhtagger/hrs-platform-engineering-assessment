# OpenTelemetry + New Relic Observability Stack

Production-ready Kubernetes observability using OpenTelemetry Collector and New Relic.

## 📋 Quick Start

```bash
# 1. Create namespace
kubectl apply -f otel/00-namespace.yaml

# 2. Create New Relic secret (replace with your key)
kubectl create secret generic newrelic-license-key \
  --from-literal=license-key='YOUR_LICENSE_KEY' \
  --namespace observability

# 3. Deploy RBAC
kubectl apply -f otel/01-serviceaccount.yaml
kubectl apply -f otel/02-rbac.yaml

# 4. Deploy collector configuration
kubectl apply -f otel/03-configmap.yaml

# 5. Deploy collectors
kubectl apply -f otel/04-collector-deployment.yaml
kubectl apply -f otel/05-collector-daemonset.yaml

# 6. Verify
kubectl get pods -n observability
```

## 🏗️ Architecture

```
Applications → OTel Collector (Deployment) → OTLP → New Relic
Nodes → OTel Collector (DaemonSet) → OTLP → New Relic
```

## 📁 Project Structure

```
3_observability/
├── otel/
│   ├── 00-namespace.yaml              # Namespace creation
│   ├── 01-serviceaccount.yaml         # Service account for RBAC
│   ├── 02-rbac.yaml                   # Cluster roles and bindings
│   ├── 03-configmap.yaml              # OTel Collector configuration
│   ├── 04-collector-deployment.yaml   # Deployment for app metrics
│   └── 05-collector-daemonset.yaml    # DaemonSet for node metrics
│
├── newrelic/
│   ├── 01-license-secret.yaml         # New Relic license key
│   └── 02-exporter-config.md          # Integration documentation
│
├── dashboards/
│   ├── dashboard-definitions.md       # NRQL queries for dashboards
│   └── sli-slo-definitions.md         # SLI/SLO specifications
│
├── alerts/
│   └── alert-policies.yaml            # Alert conditions
│
└── README.md                           # This file
```

## 🎯 Features

- **Complete Telemetry**: Metrics, traces, and logs
- **Multi-Tenant**: Isolation via labels and resource attributes
- **Production-Ready**: HA deployment, resource limits, security
- **Auto-Discovery**: Kubernetes metadata enrichment
- **Scalable**: DaemonSet + Deployment architecture

## 🔧 Configuration

### Collector Capabilities

**Metrics Collected:**
- Node CPU, memory, disk, network
- Pod and container metrics
- Kubernetes API server metrics
- Application Prometheus metrics

**Traces:**
- OTLP receiver on ports 4317 (gRPC) and 4318 (HTTP)

**Logs:**
- Container logs from `/var/log/pods`
- Structured log parsing

### Multi-Tenant Labels

Add to your application pods:

```yaml
labels:
  tenant: team-a
  environment: prod
  platform: eks
```

## 📊 Dashboards

See `dashboards/dashboard-definitions.md` for:
- Platform Dashboard (node metrics)
- Namespace Dashboard (pod health)
- Application Dashboard (RED metrics)
- CI/CD Dashboard (deployments)

## 🚨 Alerting

Alert policies in `alerts/alert-policies.yaml`:
- Infrastructure alerts (CPU, memory, disk)
- Pod crash loops
- High error rates
- Deployment failures
- SLO breaches

## 📈 SLI/SLOs

Production SLOs defined in `dashboards/sli-slo-definitions.md`:
- Availability: 99.9%
- Latency p95: < 200ms
- Error Rate: < 1%

## 🔐 Security

- TLS encryption to New Relic
- RBAC with least privilege
- Secret management
- IRSA support for AWS EKS

## 📖 Documentation

- Deployment guide in this README
- New Relic integration: `newrelic/02-exporter-config.md`
- Dashboard queries: `dashboards/dashboard-definitions.md`
- SLO definitions: `dashboards/sli-slo-definitions.md`

## 🛠️ Troubleshooting

```bash
# Check collector logs
kubectl logs -n observability -l app=otel-collector --tail=50

# Check health
kubectl port-forward -n observability svc/otel-collector 13133:13133
curl http://localhost:13133

# Check metrics
kubectl port-forward -n observability svc/otel-collector 8888:8888
curl http://localhost:8888/metrics
```

## 🔄 Updates

To update configuration:

```bash
kubectl edit configmap -n observability otel-collector-config
kubectl rollout restart deployment -n observability otel-collector-deployment
kubectl rollout restart daemonset -n observability otel-collector-daemonset
```

## 📚 Resources

- New Relic Docs: https://docs.newrelic.com/docs/more-integrations/open-source-telemetry-integrations/opentelemetry/
- OpenTelemetry: https://opentelemetry.io/docs/collector/
- Kubernetes Metrics: https://kubernetes.io/docs/concepts/cluster-administration/system-metrics/
