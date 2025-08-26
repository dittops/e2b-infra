# Docker Build and Deployment Guide

This guide explains how to build Docker images for all E2B services and deploy them either with Docker Compose or K3s.

## Quick Start

### Option 1: Automated Deployment (Recommended)
```bash
# Full local K3s deployment with all services
./quickstart.sh local

# Or just Docker Compose for development
./quickstart.sh docker-compose
```

### Option 2: Manual Build and Deploy
```bash
# Build all Docker images
./scripts/build-docker-images.sh

# Start with Docker Compose
docker-compose up -d

# Or use the simplified development compose
docker-compose -f docker-compose.dev.yml up -d
```

## Building Docker Images

### Prepare Build Contexts
```bash
# First, copy shared dependencies to each package folder
./scripts/prepare-docker-contexts.sh
```

This creates `.shared`, `.db`, and `.clickhouse` folders in each package directory as needed.

### Build All Services
```bash
# Build all images with default settings (localhost:5000 registry)
./scripts/build-docker-images.sh

# Build with custom registry
./scripts/build-docker-images.sh --registry myregistry.io --tag v1.0.0

# Build and push to registry
./scripts/build-docker-images.sh --push

# Build in parallel (faster)
./scripts/build-docker-images.sh --parallel
```

### Build Individual Services
```bash
# Build specific service
./scripts/build-docker-images.sh api
./scripts/build-docker-images.sh orchestrator
./scripts/build-docker-images.sh clickhouse

# Available services:
# - api
# - orchestrator
# - clickhouse
# - client-proxy
# - docker-reverse-proxy
# - envd
# - db
```

## Docker Compose Deployment

We provide two Docker Compose configurations:

### 1. Full Stack (docker-compose.yml)
Includes all services with proper build contexts:
```bash
# Start all services
docker-compose up -d

# View logs
docker-compose logs -f

# Stop services
docker-compose down

# Clean everything
docker-compose down -v
```

### 2. Development Stack (docker-compose.dev.yml)
Simplified stack with essential services:
```bash
# Start development services
docker-compose -f docker-compose.dev.yml up -d

# With monitoring stack
docker-compose -f docker-compose.dev.yml --profile monitoring up -d
```

## Service Architecture

### Core Services
- **PostgreSQL**: Main database (port 5432)
- **Redis**: Caching and pub/sub (port 6379)
- **ClickHouse**: Analytics database (ports 8123, 9000)
- **MinIO**: S3-compatible storage (ports 9001, 9002)

### Application Services
- **API**: REST and gRPC APIs (ports 3000, 3001)
- **Orchestrator**: Sandbox management (ports 5000, 9090)
- **Client Proxy**: Edge proxy (ports 3002, 3003)
- **Docker Reverse Proxy**: Docker API proxy (port 8080)
- **Envd**: Environment daemon (port 4000)
- **DB Migrate**: Database migration runner

### Monitoring (Optional)
- **Prometheus**: Metrics collection (port 9090)
- **Grafana**: Visualization (port 3030)
- **Loki**: Log aggregation (port 3100)

## Build Context Structure

Each package folder serves as its own Docker build context with dependencies copied locally:

```
packages/
├── api/
│   ├── .shared/     # Copy of shared package
│   ├── .db/         # Copy of db package
│   ├── .clickhouse/ # Copy of clickhouse package
│   ├── Dockerfile
│   └── ...          # API source files
├── orchestrator/
│   ├── .shared/     # Copy of shared package
│   ├── .db/         # Copy of db package
│   ├── Dockerfile
│   └── ...          # Orchestrator source files
├── db/
│   ├── .shared/     # Copy of shared package
│   ├── Dockerfile
│   └── ...          # DB migration files
└── shared/          # Original shared package
    └── ...          # Shared code
```

The `.shared`, `.db`, and `.clickhouse` folders are:
- Created by `prepare-docker-contexts.sh`
- Listed in `.gitignore` (not committed)
- Regenerated before each build

## Environment Variables

Create a `.env` file for custom settings:

```env
# Registry
DOCKER_REGISTRY=localhost:5000
IMAGE_TAG=latest

# Database
DB_PASSWORD=secure_password
CLICKHOUSE_PASSWORD=secure_password

# MinIO
MINIO_ROOT_USER=admin
MINIO_ROOT_PASSWORD=secure_password

# Grafana
GRAFANA_USER=admin
GRAFANA_PASSWORD=secure_password
```

## Using with K3s

After building images, deploy to K3s:

```bash
# 1. Ensure local registry is running
docker run -d -p 5000:5000 --restart=always --name registry registry:2

# 2. Build and push images
./scripts/build-docker-images.sh --push

# 3. Deploy with Terraform
terraform apply -var-file=k3s.tfvars
```

## Makefile Commands

Use the Makefile for common tasks:

```bash
# Build images
make -f Makefile.k3s docker-build

# Start Docker Compose
make -f Makefile.k3s docker-compose

# Full local deployment
make -f Makefile.k3s deploy-local

# View help
make -f Makefile.k3s help
```

## Troubleshooting

### Build Failures

1. **Missing dependencies**: Ensure all packages are present
   ```bash
   ls -la packages/
   ```

2. **Context issues**: The build script prepares contexts in `.build/`
   ```bash
   # Clean build directory
   rm -rf .build/
   ```

3. **Docker daemon**: Ensure Docker is running
   ```bash
   docker info
   ```

### Service Connection Issues

1. **Check service health**:
   ```bash
   docker-compose ps
   docker-compose logs <service-name>
   ```

2. **Test connectivity**:
   ```bash
   # Test API
   curl http://localhost:3000/health
   
   # Test Redis
   redis-cli -h localhost ping
   
   # Test PostgreSQL
   psql -h localhost -U e2b -d e2b -c "SELECT 1"
   ```

3. **Network issues**:
   ```bash
   # Check network
   docker network ls
   docker network inspect e2b-infra_e2b-network
   ```

### Registry Issues

1. **Local registry not accessible**:
   ```bash
   # Restart registry
   docker restart registry
   
   # Check registry catalog
   curl http://localhost:5000/v2/_catalog
   ```

2. **K3s can't pull from localhost:5000**:
   ```bash
   # Configure K3s to trust local registry
   sudo cat <<EOF > /etc/rancher/k3s/registries.yaml
   mirrors:
     "localhost:5000":
       endpoint:
         - "http://localhost:5000"
   EOF
   
   sudo systemctl restart k3s
   ```

## Clean Up

```bash
# Stop Docker Compose services
docker-compose down

# Remove volumes
docker-compose down -v

# Clean build artifacts
rm -rf .build/

# Remove all images
docker rmi $(docker images 'localhost:5000/e2b/*' -q)

# Stop local registry
docker stop registry && docker rm registry
```