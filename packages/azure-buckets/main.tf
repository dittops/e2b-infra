terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.115.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "3.5.1"
    }
  }
}

# Random suffix for storage account names (must be globally unique)
resource "random_string" "storage_suffix" {
  length  = 8
  special = false
  upper   = false
}

# Main storage account for all buckets
resource "azurerm_storage_account" "main" {
  name                     = "${var.storage_account_name_prefix}${random_string.storage_suffix.result}"
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  
  blob_properties {
    delete_retention_policy {
      days = 7
    }
  }

  tags = var.labels
}

# Loki storage container
resource "azurerm_storage_container" "loki_storage" {
  name                  = "loki-storage"
  storage_account_name  = azurerm_storage_account.main.name
  container_access_type = "private"
}

# Environment docker contexts container
resource "azurerm_storage_container" "envs_docker_context" {
  name                  = "envs-docker-context"
  storage_account_name  = azurerm_storage_account.main.name
  container_access_type = "private"
}

# Instance setup container
resource "azurerm_storage_container" "setup" {
  name                  = "instance-setup"
  storage_account_name  = azurerm_storage_account.main.name
  container_access_type = "private"
}

# Firecracker kernels container
resource "azurerm_storage_container" "fc_kernels" {
  name                  = "fc-kernels"
  storage_account_name  = azurerm_storage_account.main.name
  container_access_type = "private"
}

# Firecracker versions container
resource "azurerm_storage_container" "fc_versions" {
  name                  = "fc-versions"
  storage_account_name  = azurerm_storage_account.main.name
  container_access_type = "private"
}

# Firecracker environment pipeline container
resource "azurerm_storage_container" "fc_env_pipeline" {
  name                  = "fc-env-pipeline"
  storage_account_name  = azurerm_storage_account.main.name
  container_access_type = "private"
}

# ClickHouse backups container (with separate storage account for archive tier)
resource "azurerm_storage_account" "clickhouse_backups" {
  name                     = "${var.storage_account_name_prefix}ch${random_string.storage_suffix.result}"
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  access_tier              = "Cool"  # Azure equivalent of GCP NEARLINE

  blob_properties {
    delete_retention_policy {
      days = 0
    }
  }

  tags = var.labels
}

resource "azurerm_storage_container" "clickhouse_backups" {
  name                  = "clickhouse-backups"
  storage_account_name  = azurerm_storage_account.clickhouse_backups.name
  container_access_type = "private"
}

# Lifecycle management for ClickHouse backups (delete after 30 days)
resource "azurerm_storage_management_policy" "clickhouse_backups_lifecycle" {
  storage_account_id = azurerm_storage_account.clickhouse_backups.id

  rule {
    name    = "delete-old-backups"
    enabled = true
    
    filters {
      blob_types = ["blockBlob"]
    }
    
    actions {
      base_blob {
        delete_after_days_since_modification_greater_than = 30
      }
    }
  }
}

# Templates storage container
resource "azurerm_storage_container" "fc_templates" {
  name                  = var.fc_template_storage_name
  storage_account_name  = azurerm_storage_account.main.name
  container_access_type = "private"
}

# Build cache container
resource "azurerm_storage_container" "fc_build_cache" {
  name                  = "fc-build-cache"
  storage_account_name  = azurerm_storage_account.main.name
  container_access_type = "private"
}

# Public builds container (only for production)
resource "azurerm_storage_container" "public_builds" {
  count                 = var.is_production ? 1 : 0
  name                  = "public-builds"
  storage_account_name  = azurerm_storage_account.main.name
  container_access_type = "blob"  # Public read access
}

# Role assignments for managed identity
resource "azurerm_role_assignment" "storage_blob_contributor" {
  scope                = azurerm_storage_account.main.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = var.managed_identity_id
}

resource "azurerm_role_assignment" "clickhouse_storage_blob_contributor" {
  scope                = azurerm_storage_account.clickhouse_backups.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = var.managed_identity_id
}

# Lifecycle policies for Loki storage (delete after 8 days)
resource "azurerm_storage_management_policy" "loki_lifecycle" {
  storage_account_id = azurerm_storage_account.main.id

  rule {
    name    = "delete-old-loki-logs"
    enabled = true
    
    filters {
      blob_types   = ["blockBlob"]
      prefix_match = ["loki-storage/"]
    }
    
    actions {
      base_blob {
        delete_after_days_since_modification_greater_than = 8
      }
    }
  }
}