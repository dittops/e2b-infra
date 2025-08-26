# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Common Development Commands

### Environment Setup
```bash
# Switch between environments (prod/staging/dev)
make switch-env ENV={prod,staging,dev}

# Login to Google Cloud
make login-gcloud

# Initialize Terraform for environment
make init

# Setup SSH access for debugging
make setup-ssh
```

### Building and Deployment
```bash
# Build and upload all services
make build-and-upload

# Build specific service
make build-and-upload/api
make build-and-upload/orchestrator
make build-and-upload/envd
make build-and-upload/client-proxy
make build-and-upload/template-manager
make build-and-upload/docker-reverse-proxy
make build-and-upload/clickhouse-migrator

# Plan and apply Terraform changes
make plan
make apply

# Deploy only Nomad jobs
make plan-only-jobs
make apply

# Deploy specific Nomad job
make plan-only-jobs/{job-name}
```

### Testing and Quality
```bash
# Run Go tests for all packages
make test

# Run integration tests
make test-integration

# Connect to orchestrator for local testing
make connect-orchestrator

# Format and lint Go code
make fmt
make lint

# Generate code from protobuf/OpenAPI specs
make generate
```

### Database Operations
```bash
# Run database migrations
make migrate
```

## High-Level Architecture

### Core Services

**API Service** (`packages/api/`)
- Main REST API service handling client requests
- Authentication/authorization via Supabase
- Manages sandboxes, templates, teams, and API keys
- Communicates with Orchestrator for sandbox operations
- Uses instance cache for performance optimization

**Orchestrator** (`packages/orchestrator/`)
- Manages sandbox lifecycle (create, pause, resume, kill)
- Handles template management and caching
- Manages network allocation and firewall rules
- Integrates with Firecracker for VM management
- Implements NBD (Network Block Device) for rootfs management
- Snapshot and restore functionality for sandboxes

**Envd** (`packages/envd/`)
- Environment daemon running inside sandboxes
- Provides filesystem and process management APIs
- WebSocket-based communication for real-time operations
- Handles port forwarding and network scanning
- Authentication via shared secrets

**Client Proxy** (`packages/client-proxy/`)
- Edge service for routing WebSocket connections
- Service discovery for orchestrators and API nodes
- Sandbox catalog management (in-memory or Redis)
- Handles sandbox logs streaming

**Template Manager** (`packages/orchestrator/internal/template/`)
- Builds and manages Docker-based templates
- Handles template layer uploads and caching
- Integrates with storage backends (GCS/S3)

### Infrastructure Components

**Storage**
- Uses GCP/AWS object storage for templates and snapshots
- Local caching with NFS for performance
- Configurable storage backends via interfaces

**Database**
- PostgreSQL (via Supabase) for persistent data
- ClickHouse for metrics and analytics
- Redis for caching and session management

**Service Discovery**
- DNS-based service discovery
- Support for Kubernetes, EC2, and static configurations
- Consul for service registration and health checking

**Deployment**
- Terraform for infrastructure provisioning
- Nomad for container orchestration
- Docker for service containerization
- Packer for building VM images

### Key Design Patterns

1. **gRPC for Inter-Service Communication**: Orchestrator, Template Manager, and analytics services use gRPC with protobuf definitions

2. **Storage Abstraction**: All storage operations go through interfaces allowing swappable backends (GCS, S3, local filesystem)

3. **Instance Caching**: Pre-warmed sandbox instances to reduce cold start times

4. **Network Isolation**: Each sandbox gets isolated network with configurable internet access and firewall rules

5. **Snapshot/Resume**: Sandboxes can be paused (snapshot to storage) and resumed from exact state

6. **Multi-Cluster Support**: Templates and sandboxes can be deployed to different clusters based on configuration

7. **Monitoring Integration**: Built-in OpenTelemetry support for traces, metrics, and logs (Grafana, Loki, ClickHouse)

## Project Structure

- `packages/` - Core service implementations
  - `api/` - REST API service
  - `orchestrator/` - Sandbox and template management
  - `envd/` - Environment daemon for sandboxes  
  - `client-proxy/` - WebSocket routing and edge services
  - `db/` - Database migrations and queries
  - `shared/` - Shared libraries and utilities
  - `clickhouse/` - Metrics database and migrations
  
- `terraform/` - Infrastructure as Code
- `tests/` - Integration and E2E tests
- `scripts/` - Build and deployment scripts
- `spec/` - OpenAPI specifications

## Key Files to Understand

- `main.tf` - Root Terraform configuration
- `Makefile` - Primary build and deployment commands
- `go.work` - Go workspace configuration for multi-module setup
- `packages/*/main.go` - Service entry points
- `packages/shared/` - Common types, interfaces, and utilities used across services