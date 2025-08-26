# E2B Infrastructure - K3s Deployment Guide

This guide explains how to deploy the E2B infrastructure on K3s (lightweight Kubernetes) instead of Google Cloud Platform.

## Overview

The K3s deployment replaces GCP-specific resources with Kubernetes-native equivalents:

### Resource Mapping

| GCP Resource | K3s/Kubernetes Equivalent |
|-------------|--------------------------|
| Compute Instance Groups | Kubernetes Deployments/StatefulSets |
| Cloud Storage (GCS) | Persistent Volume Claims with local/NFS storage |
| Secret Manager | Kubernetes Secrets |
| Cloud SQL/Redis | In-cluster Redis/PostgreSQL |
| Load Balancers | Kubernetes Services + Ingress |
| Filestore (NFS) | NFS Provisioner or local storage |
| Artifact Registry | Local Docker Registry or external registry |
| IAM/Service Accounts | Kubernetes RBAC + Service Accounts |
| Nomad/Consul | Native Kubernetes orchestration |

## Prerequisites

- Linux server(s) with minimum requirements:
  - 4 CPU cores
  - 8GB RAM
  - 100GB disk space
  - Ubuntu 20.04+ or similar
- Root or sudo access
- Internet connectivity for downloading packages

## Installation

### 1. Install K3s

#### Single Node Setup
```bash
# Make the setup script executable
chmod +x scripts/setup-k3s.sh

# Install K3s server (single node)
sudo ./scripts/setup-k3s.sh server
```

#### Multi-Node Setup
```bash
# On the master node
sudo ./scripts/setup-k3s.sh server
# Note the token and server URL displayed

# On worker nodes
sudo ./scripts/setup-k3s.sh agent https://<master-ip>:6443
# Enter the token when prompted
```

### 2. Configure Terraform

```bash
# Copy the example tfvars file
cp k3s.tfvars.example k3s.tfvars

# Edit the configuration
vim k3s.tfvars
```

Key configuration options:
- `kubeconfig_path`: Path to your kubeconfig file (usually `~/.kube/config`)
- `namespace`: Kubernetes namespace for deployment
- `environment`: Environment name (dev/staging/production)
- `*_replicas`: Number of replicas for each service
- `*_resources`: CPU and memory limits for services
- `domain`: Base domain for ingress routes

### 3. Deploy Infrastructure

```bash
# Initialize Terraform
terraform init

# Review the deployment plan
terraform plan -var-file=k3s.tfvars

# Apply the configuration
terraform apply -var-file=k3s.tfvars
```

## Architecture

### Core Components

1. **API Service** (`k3s-modules/api/`)
   - REST and gRPC APIs
   - Horizontal pod autoscaling
   - Ingress configuration

2. **Orchestrator** (`k3s-modules/orchestrator/`)
   - StatefulSet for persistent state
   - Manages sandbox lifecycle
   - Integrated with Kubernetes API

3. **Storage** (`k3s-modules/storage/`)
   - Redis for caching
   - ClickHouse for analytics
   - Persistent volume claims

4. **Monitoring**
   - Prometheus for metrics
   - Grafana for visualization
   - Loki for log aggregation

### Service Discovery

Services communicate using Kubernetes DNS:
- API: `e2b-api.e2b-infra.svc.cluster.local`
- Redis: `e2b-redis.e2b-infra-storage.svc.cluster.local`
- ClickHouse: `e2b-clickhouse.e2b-infra-storage.svc.cluster.local`

### Storage

Three storage options are supported:

1. **Local Path** (default)
   - Uses local disk on nodes
   - Good for development/testing

2. **NFS** (optional)
   - Shared storage across nodes
   - Enable with `nfs_enabled = true`

3. **External Storage**
   - Configure custom storage class
   - Set `storage_class` variable

## Networking

### Ingress Routes

With ingress enabled, services are accessible at:
- API: `api.<domain>`
- Grafana: `grafana.<domain>` (if monitoring enabled)

### TLS/SSL

Enable TLS with Let's Encrypt:
```hcl
tls_enabled = true
domain = "your-domain.com"
```

## Scaling

### Horizontal Scaling
```bash
# Scale API service
kubectl scale deployment e2b-api -n e2b-infra --replicas=5

# Or update tfvars and re-apply
api_replicas = 5
```

### Vertical Scaling
Update resource limits in tfvars:
```hcl
api_resources = {
  requests = {
    memory = "1Gi"
    cpu    = "1000m"
  }
  limits = {
    memory = "2Gi"
    cpu    = "2000m"
  }
}
```

## Monitoring

Access monitoring dashboards:
```bash
# Port-forward Grafana
kubectl port-forward -n e2b-infra-monitoring svc/prometheus-grafana 3000:80

# Access at http://localhost:3000
# Default credentials: admin / <grafana_password from terraform output>
```

## Backup and Recovery

### Manual Backup
```bash
# Backup all resources
kubectl get all -n e2b-infra -o yaml > backup.yaml

# Backup persistent volumes
for pvc in $(kubectl get pvc -n e2b-infra -o name); do
  kubectl get $pvc -n e2b-infra -o yaml > ${pvc##*/}.yaml
done
```

### Automated Backups
Enable in tfvars:
```hcl
backup_enabled = true
backup_schedule = "0 2 * * *"  # Daily at 2 AM
backup_retention_days = 30
```

## Troubleshooting

### Check Pod Status
```bash
kubectl get pods -n e2b-infra
kubectl describe pod <pod-name> -n e2b-infra
kubectl logs <pod-name> -n e2b-infra
```

### Storage Issues
```bash
# Check PVC status
kubectl get pvc -n e2b-infra

# Check storage class
kubectl get storageclass
```

### Network Issues
```bash
# Test service connectivity
kubectl run -it --rm debug --image=busybox --restart=Never -n e2b-infra -- sh
# Inside the pod:
nslookup e2b-api
wget -O- http://e2b-api:3000/health
```

## Migration from GCP

### Data Migration

1. **Export data from GCP:**
```bash
# Export from Cloud SQL
gcloud sql export sql <instance> gs://<bucket>/backup.sql

# Export from GCS
gsutil -m cp -r gs://<source-bucket>/* ./data/
```

2. **Import to K3s:**
```bash
# Import to PostgreSQL pod
kubectl exec -i <postgres-pod> -n e2b-infra -- psql -U postgres < backup.sql

# Copy files to persistent volumes
kubectl cp ./data <pod>:/path/to/storage -n e2b-infra
```

### Secret Migration
```bash
# Export from GCP Secret Manager
for secret in $(gcloud secrets list --format="value(name)"); do
  gcloud secrets versions access latest --secret=$secret > $secret.txt
done

# Create Kubernetes secrets
kubectl create secret generic my-secret --from-file=./secrets/ -n e2b-infra
```

## Production Considerations

1. **High Availability**
   - Use multiple master nodes
   - Configure pod anti-affinity rules
   - Set up database replication

2. **Security**
   - Enable network policies
   - Use pod security policies
   - Implement RBAC properly
   - Rotate secrets regularly

3. **Performance**
   - Monitor resource usage
   - Tune resource limits
   - Configure HPA properly
   - Use SSD storage for databases

4. **Disaster Recovery**
   - Regular backups to external storage
   - Test restore procedures
   - Document recovery steps
   - Multi-region deployment (if needed)

## Cleanup

To remove the deployment:
```bash
# Remove Terraform resources
terraform destroy -var-file=k3s.tfvars

# Uninstall K3s (optional)
/usr/local/bin/k3s-uninstall.sh
```

## Support

For issues or questions:
1. Check pod logs: `kubectl logs -n e2b-infra <pod-name>`
2. Review events: `kubectl get events -n e2b-infra`
3. Check resource status: `kubectl describe <resource-type> <resource-name> -n e2b-infra`