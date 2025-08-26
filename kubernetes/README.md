# E2B Infrastructure on K3s/Kubernetes

This directory contains Kubernetes manifests for deploying E2B infrastructure on a K3s or standard Kubernetes cluster.

## Prerequisites

- K3s or Kubernetes cluster (v1.24+)
- kubectl configured to access your cluster
- Docker for building images
- At least 16GB RAM and 8 CPU cores available in the cluster
- KVM support on nodes for Firecracker (for orchestrator)

## Quick Start

1. **Set up environment variables:**
   ```bash
   cp .env.k3s .env.k3s.local
   # Edit .env.k3s.local with your configuration
   export $(cat .env.k3s.local | xargs)
   ```

2. **Deploy infrastructure:**
   ```bash
   # Deploy all components
   make k3s-deploy
   
   # Check deployment status
   make k3s-status
   ```

3. **Build and push images:**
   ```bash
   # Build all service images
   make k3s-build-images
   
   # Push to local registry
   make k3s-push-images
   ```

## Architecture Changes from GCP

### Storage
- **Object Storage**: MinIO replaces Google Cloud Storage
  - Buckets are created automatically on startup
  - S3-compatible API for seamless integration
  - Persistent volumes for data retention

- **Container Registry**: Docker Registry v2 with MinIO backend
  - Replaces Google Container Registry
  - Images stored in MinIO buckets

### Secrets Management
- **Kubernetes Secrets**: Native K8s secrets replace Google Secret Manager
  - Secrets stored in `e2b-system` namespace
  - RBAC controls for access management

### Service Discovery
- **Kubernetes DNS**: Native K8s service discovery
  - Services accessible via `<service>.e2b-system.svc.cluster.local`
  - Replaces Consul service discovery

### Load Balancing
- **K3s LoadBalancer**: Built-in K3s load balancer
  - Exposes API service externally
  - Internal services use ClusterIP

### Networking
- **CNI Plugin**: K3s default (Flannel) or custom CNI
  - Pod-to-pod communication
  - Network policies for security

## Component Overview

### Core Services

1. **API Service** (`kubernetes/services/api.yaml`)
   - REST API for client interactions
   - LoadBalancer service type for external access
   - 2 replicas for high availability

2. **Orchestrator** (`kubernetes/services/orchestrator.yaml`)
   - DaemonSet deployment (one per node)
   - Requires privileged access for Firecracker
   - Host networking for VM management

3. **Storage Services**
   - MinIO: Object storage
   - Docker Registry: Container images
   - NFS (optional): Shared cache

4. **Databases**
   - PostgreSQL: Main database
   - Redis: Caching and sessions
   - ClickHouse: Metrics and analytics

## Deployment Commands

```bash
# Deploy namespace
make k3s-namespace

# Deploy storage (MinIO, Registry)
make k3s-storage

# Deploy databases (PostgreSQL, Redis, ClickHouse)
make k3s-databases

# Deploy services (API, Orchestrator, etc.)
make k3s-services

# Deploy monitoring stack
make k3s-monitoring

# Full deployment
make k3s-deploy

# Check status
make k3s-status

# View logs
make k3s-logs

# Delete everything
make k3s-delete
```

## Configuration

### Environment Variables

Key environment variables in `.env.k3s`:

```bash
# Storage
STORAGE_PROVIDER=MinIO
MINIO_ENDPOINT=minio.e2b-system.svc.cluster.local:9000
MINIO_ACCESS_KEY=minioadmin
MINIO_SECRET_KEY=minioadmin

# Registry
ARTIFACTS_REGISTRY_PROVIDER=MinIO
DOCKER_REGISTRY_URL=registry.e2b-system.svc.cluster.local:5000

# Service Discovery
SERVICE_DISCOVERY_TYPE=kubernetes
K8S_NAMESPACE=e2b-system

# Databases
POSTGRES_CONNECTION_STRING=postgresql://postgres:postgres@postgres.e2b-system.svc.cluster.local:5432/e2b
REDIS_URL=redis.e2b-system.svc.cluster.local:6379
```

### Scaling

Adjust replica counts in deployment manifests:

```yaml
spec:
  replicas: 3  # Increase for more capacity
```

For orchestrator (DaemonSet), it automatically scales with nodes.

## Firecracker on Kubernetes

The orchestrator runs Firecracker VMs inside Kubernetes pods:

1. **Privileged Pods**: Required for KVM access
2. **Host Devices**: Mounts `/dev/kvm` and `/dev/net/tun`
3. **Host Networking**: Optional for direct network access
4. **Node Selection**: Use node labels for dedicated VM nodes

### Node Preparation

Ensure nodes have:
```bash
# Check KVM support
ls -la /dev/kvm

# Enable KVM module if needed
sudo modprobe kvm
sudo modprobe kvm_intel  # or kvm_amd

# Set permissions
sudo chmod 666 /dev/kvm
```

## Monitoring

Deploy monitoring stack (optional):
```bash
make k3s-monitoring
```

Includes:
- Prometheus: Metrics collection
- Grafana: Dashboards
- Loki: Log aggregation
- OpenTelemetry: Distributed tracing

## Troubleshooting

### Common Issues

1. **Pods not starting:**
   ```bash
   kubectl describe pod <pod-name> -n e2b-system
   kubectl logs <pod-name> -n e2b-system
   ```

2. **Storage issues:**
   ```bash
   # Check PVC status
   kubectl get pvc -n e2b-system
   
   # Check MinIO
   kubectl logs -n e2b-system deployment/minio
   ```

3. **Orchestrator issues:**
   ```bash
   # Check KVM availability
   kubectl exec -n e2b-system <orchestrator-pod> -- ls -la /dev/kvm
   
   # Check logs
   kubectl logs -n e2b-system <orchestrator-pod>
   ```

### Debug Commands

```bash
# Get all resources in namespace
kubectl get all -n e2b-system

# Describe a service
kubectl describe svc api -n e2b-system

# Port forward for debugging
kubectl port-forward -n e2b-system svc/api 3000:3000

# Execute into a pod
kubectl exec -it -n e2b-system <pod-name> -- /bin/sh

# Check events
kubectl get events -n e2b-system --sort-by='.lastTimestamp'
```

## Production Considerations

1. **High Availability:**
   - Use multiple replicas for stateless services
   - Set up PostgreSQL replication
   - Use Redis Sentinel or Cluster mode

2. **Backup:**
   - Regular database backups
   - MinIO bucket replication
   - Persistent volume snapshots

3. **Security:**
   - Enable TLS/SSL for all services
   - Use strong passwords and rotate regularly
   - Implement network policies
   - Enable audit logging

4. **Resource Limits:**
   - Set appropriate CPU/memory requests and limits
   - Use horizontal pod autoscaling
   - Monitor resource usage

5. **Ingress:**
   - Deploy ingress controller (nginx, traefik)
   - Configure TLS certificates
   - Set up domain names

## Migration from GCP

To migrate existing data from GCP:

1. **Export data from GCP:**
   - Database dumps from Cloud SQL
   - Object storage data from GCS
   - Container images from GCR

2. **Import to K3s:**
   - Restore database dumps
   - Copy objects to MinIO
   - Push images to local registry

3. **Update configuration:**
   - Change environment variables
   - Update DNS records
   - Modify client SDKs to use new endpoints