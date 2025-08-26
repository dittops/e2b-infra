# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Repository Overview

E2B Infrastructure is an open-source platform for AI code interpreting that provides isolated sandbox environments. This repository contains the infrastructure services that power the E2B platform, deployed using Terraform and Nomad on Google Cloud (with AWS support in progress).

## Key Commands

### Environment Setup
- `make switch-env ENV={prod,staging,dev}` - Switch between environments
- `make login-gcloud` - Authenticate with Google Cloud
- `make init` - Initialize Terraform state and infrastructure

### Development & Testing
- `make test` - Run all Go tests across packages
- `make test-integration` - Run integration tests
- `make fmt` - Format Go and Terraform code
- `make lint` - Run golangci-lint on all packages
- `make generate` - Regenerate API stubs and types from OpenAPI specs

### Building & Deployment
- `make build-and-upload` - Build and upload all services to container registry
- `make build-and-upload/{service}` - Build specific service (api, orchestrator, envd, client-proxy, etc.)
- `make plan` - Plan Terraform changes
- `make apply` - Apply Terraform changes (after reviewing plan)
- `make plan-only-jobs` - Plan only Nomad job changes
- `make migrate` - Run database migrations

### Package-Specific Development
For individual packages, use their local Makefiles:
- `cd packages/api && make dev` - Run API with hot reload using air
- `cd packages/envd && make build && make start-docker` - Build and run envd in Docker locally
- `cd packages/orchestrator && make run` - Run orchestrator locally

## Architecture Overview

### Core Services

**API Service** (`packages/api`)
- REST API gateway handling client requests for sandbox and template management
- Communicates with orchestrator nodes via gRPC
- Uses PostgreSQL for persistent storage and Redis for caching
- Implements authentication/authorization and team management

**Orchestrator** (`packages/orchestrator`)
- Core engine managing sandbox lifecycle and template operations
- Handles Firecracker VM management, network allocation, and storage
- Can run as orchestrator-only or combined orchestrator+template-manager
- Exposes gRPC API for other services

**Environment Daemon (envd)** (`packages/envd`)
- Runs inside each sandbox VM providing filesystem and process APIs
- HTTP/Connect RPC API for SDK communication
- Handles process execution, file operations, and port forwarding

**Client Proxy** (`packages/client-proxy`)
- Load balancer and service discovery layer
- Routes traffic to appropriate orchestrator nodes
- Maintains sandbox catalog in Redis
- Supports DNS, Kubernetes, and EC2 service discovery

### Database Architecture

- **PostgreSQL**: Primary datastore for teams, templates, sandboxes, API keys
  - Uses Ent ORM for type-safe operations
  - Row-level security for multi-tenancy
- **ClickHouse**: Analytics and metrics storage for monitoring/billing
- **Redis**: Caching layer for auth tokens and instance metadata

### Communication Patterns

- API ↔ Orchestrator: gRPC for sandbox operations
- Client ↔ API: REST/HTTP with OpenAPI specifications
- Orchestrator ↔ envd: HTTP/Connect RPC for in-sandbox management
- Services use structured logging (Zap) and OpenTelemetry for tracing

### Code Generation

The project uses code generation extensively:
- API types from OpenAPI specs using oapi-codegen
- Database models using Ent ORM
- gRPC service definitions

Always run `make generate` after modifying:
- OpenAPI specs in `spec/`
- Database schemas in `packages/db/internal/ent/schema/`
- Protocol buffer definitions

### Testing Strategy

- Unit tests in each package directory
- Integration tests in `tests/integration/` requiring full stack
- Use `go test -race` for concurrency testing
- Mock external dependencies using interfaces

### Environment Variables

Key environment variables are loaded from `.env.{ENV}` files:
- `POSTGRES_CONNECTION_STRING` - Database connection
- `GCP_PROJECT_ID`, `GCP_REGION`, `GCP_ZONE` - GCP configuration
- `DOMAIN_NAME` - Base domain for services
- `TERRAFORM_ENVIRONMENT` - Current deployment environment

Secrets are managed in GCP Secret Manager after initial creation.

## Development Best Practices

- Use Go workspace mode (`go.work`) for multi-module development
- Follow existing code patterns in each package
- Run `make fmt` and `make lint` before committing
- Generate code rather than writing boilerplate manually
- Use structured logging with appropriate log levels
- Add OpenTelemetry spans for cross-service operations