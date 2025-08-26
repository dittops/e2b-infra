# Azure Migration Guide for E2B Infrastructure

This guide provides instructions for deploying E2B infrastructure on Microsoft Azure.

## Prerequisites

### Tools Required
- [Azure CLI](https://docs.microsoft.com/en-us/cli/azure/install-azure-cli)
- [Terraform](https://developer.hashicorp.com/terraform/tutorials/aws-get-started/install-cli) (v1.5.x)
- [Docker](https://docs.docker.com/engine/install/)
- [Golang](https://go.dev/doc/install)
- [Packer](https://developer.hashicorp.com/packer/tutorials/docker-get-started/get-started-install-cli#installing-packer)

### Accounts Required
- Azure subscription with sufficient quotas
- Cloudflare account with domain configured
- PostgreSQL database (Supabase or Azure Database for PostgreSQL)
- Optional: Grafana Cloud account for monitoring
- Optional: PostHog account for analytics

## Migration Steps

### 1. Initial Setup

```bash
# Clone the repository
git clone https://github.com/e2b-dev/infra.git
cd infra

# Create your Azure environment file
cp .env.azure.template .env.azure.dev
# Edit .env.azure.dev with your Azure configuration
```

### 2. Configure Azure Environment Variables

Edit `.env.azure.dev` with your specific values:

```bash
# Essential Azure Configuration
AZURE_SUBSCRIPTION_ID=your-subscription-id
AZURE_TENANT_ID=your-tenant-id
AZURE_RESOURCE_GROUP_NAME=e2b-infra-dev-rg
AZURE_LOCATION=eastus

# Domain Configuration
DOMAIN_NAME=your-domain.com

# Database Configuration
POSTGRES_CONNECTION_STRING=postgresql://user:pass@host:5432/dbname

# Storage Provider
STORAGE_PROVIDER=AzureBlob
```

### 3. Azure Authentication

```bash
# Login to Azure
make -f Makefile.azure login-azure

# Set your environment
make -f Makefile.azure switch-env-azure ENV=dev
```

### 4. Initialize Infrastructure

```bash
# Initialize Terraform with Azure backend
make -f Makefile.azure init-azure
```

### 5. Build and Upload Container Images

```bash
# Build and push all service images to Azure Container Registry
make -f Makefile.azure build-and-upload-azure
```

### 6. Copy Firecracker Builds

```bash
# Copy kernel and rootfs builds to your Azure storage
make -f Makefile.azure copy-public-builds-azure
```

### 7. Run Database Migrations

```bash
# Apply database migrations
make migrate
```

### 8. Configure Secrets in Azure Key Vault

After initial deployment, update these secrets in Azure Key Vault via the Azure Portal:

1. **Cloudflare API Token**: 
   - Navigate to Azure Portal > Key Vault > Secrets
   - Update `{prefix}cloudflare-api-token`

2. **PostgreSQL Connection String**:
   - Update `{prefix}postgres-connection-string`

3. **Supabase JWT Secret** (if using E2B Dashboard):
   - Update `{prefix}supabase-jwt-secrets`

4. **Monitoring Secrets** (optional):
   - Update `{prefix}grafana-api-key`
   - Update `{prefix}posthog-api-key`

### 9. Deploy Infrastructure

```bash
# Plan the deployment
make -f Makefile.azure plan-azure

# Apply the infrastructure
make -f Makefile.azure apply-azure
```

### 10. Verify Deployment

```bash
# Check VM Scale Sets
az vmss list --resource-group $AZURE_RESOURCE_GROUP_NAME --output table

# Check Application Gateway
az network application-gateway list --resource-group $AZURE_RESOURCE_GROUP_NAME --output table

# Check Storage Accounts
az storage account list --resource-group $AZURE_RESOURCE_GROUP_NAME --output table
```

## Architecture Mapping

### GCP to Azure Service Mapping

| GCP Service | Azure Equivalent | Notes |
|------------|------------------|-------|
| Compute Engine | Virtual Machines | Direct equivalent |
| Instance Groups | VM Scale Sets | Auto-scaling support |
| Cloud Storage (GCS) | Blob Storage | Object storage |
| Secret Manager | Key Vault | Secrets management |
| Artifact Registry | Container Registry | Docker images |
| Certificate Manager | Key Vault Certificates | SSL/TLS certs |
| Cloud Load Balancing | Application Gateway | L7 load balancer |
| Cloud Armor | Azure WAF | Web application firewall |
| Filestore | Azure Files | Shared file storage |
| Cloud DNS | Azure DNS (optional) | Can continue using Cloudflare |
| Cloud Logging | Azure Monitor Logs | Centralized logging |
| Cloud Monitoring | Azure Monitor Metrics | Metrics and alerting |

### VM Size Mapping

| GCP Machine Type | Azure VM Size | vCPUs | Memory |
|-----------------|---------------|-------|---------|
| n1-standard-2 | Standard_D2s_v3 | 2 | 8 GB |
| n1-standard-4 | Standard_D4s_v3 | 4 | 16 GB |
| n1-standard-8 | Standard_D8s_v3 | 8 | 32 GB |
| n1-highmem-2 | Standard_E2s_v3 | 2 | 16 GB |
| n1-highmem-4 | Standard_E4s_v3 | 4 | 32 GB |

## SDK Configuration

### JavaScript/TypeScript SDK
```javascript
import { Sandbox } from "@e2b/sdk";

const sandbox = new Sandbox({
  domain: "your-azure-domain.com",
  apiKey: "your-api-key"
});
```

### Python SDK
```python
from e2b import Sandbox

sandbox = Sandbox(
    domain="your-azure-domain.com",
    api_key="your-api-key"
)
```

## Storage Provider Configuration

The system supports both GCP and Azure storage providers. Configure via environment variable:

```bash
# For Azure Blob Storage
STORAGE_PROVIDER=AzureBlob
AZURE_STORAGE_ACCOUNT_NAME=your-storage-account
AZURE_STORAGE_ACCOUNT_KEY=your-storage-key  # Optional with Managed Identity

# For local development
STORAGE_PROVIDER=Local
LOCAL_TEMPLATE_STORAGE_BASE_PATH=/tmp/templates
```

## Managed Identity

The Azure deployment uses User-Assigned Managed Identity for authentication where possible:
- Storage account access
- Key Vault secrets
- Container Registry pull/push
- VM Scale Set operations

## Monitoring and Logging

### Azure Monitor Integration
- Logs are sent to Log Analytics Workspace
- Metrics are collected in Azure Monitor
- Alerts can be configured via Azure Portal

### Grafana Integration (Optional)
- Continue using existing Grafana Cloud setup
- Configure Azure Monitor as data source

## Troubleshooting

### Common Issues

1. **Storage Access Issues**
   ```bash
   # Verify Managed Identity has Storage Blob Data Contributor role
   az role assignment list --assignee <managed-identity-client-id>
   ```

2. **Container Registry Authentication**
   ```bash
   # Refresh ACR credentials
   az acr login --name $AZURE_REGISTRY_NAME
   ```

3. **Key Vault Access**
   ```bash
   # Verify Key Vault access policies
   az keyvault show --name <key-vault-name> --query "properties.accessPolicies"
   ```

4. **VM Scale Set Issues**
   ```bash
   # Check instance health
   az vmss list-instances --resource-group $AZURE_RESOURCE_GROUP_NAME \
     --name <vmss-name> --output table
   ```

## Rollback Procedure

If you need to rollback:

1. **Terraform State Rollback**
   ```bash
   # List state versions
   terraform state list
   
   # Rollback to previous version
   terraform apply -target=<specific-resource>
   ```

2. **Container Image Rollback**
   ```bash
   # Tag previous version as latest
   az acr repository show-tags --name $AZURE_REGISTRY_NAME \
     --repository orchestration --orderby time_desc
   ```

## Cost Optimization

### Recommendations
1. Use **Spot Instances** for non-critical workloads
2. Enable **Auto-shutdown** for development VMs
3. Use **Reserved Instances** for production
4. Configure **Lifecycle Policies** for storage
5. Use **Azure Hybrid Benefit** if you have Windows Server licenses

### Cost Monitoring
```bash
# View current costs
az consumption usage list --subscription $AZURE_SUBSCRIPTION_ID \
  --start-date 2024-01-01 --end-date 2024-01-31

# Set up budget alerts
az consumption budget create --amount 1000 \
  --budget-name "E2B-Monthly" \
  --resource-group $AZURE_RESOURCE_GROUP_NAME
```

## Security Best Practices

1. **Enable Azure Security Center**
2. **Use Private Endpoints** for storage and Key Vault
3. **Enable Network Security Groups** with restrictive rules
4. **Implement Azure Policy** for compliance
5. **Enable Diagnostic Logs** for all resources
6. **Use Azure Bastion** for secure VM access
7. **Enable MFA** for Azure AD accounts

## Support

For Azure-specific issues:
- Check Azure Service Health: https://status.azure.com
- Azure Support: https://azure.microsoft.com/support

For E2B-specific issues:
- GitHub Issues: https://github.com/e2b-dev/infra/issues
- Documentation: https://e2b.dev/docs