terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.115.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 2.53.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "3.5.1"
    }
  }
}

data "azurerm_client_config" "current" {}

# Resource Group
resource "azurerm_resource_group" "main" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.labels
}

# User Assigned Managed Identity
resource "azurerm_user_assigned_identity" "main" {
  name                = "${var.prefix}identity"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  tags                = var.labels
}

# Key Vault for secrets
resource "azurerm_key_vault" "main" {
  name                        = "${var.prefix}kv${random_string.kv_suffix.result}"
  location                    = azurerm_resource_group.main.location
  resource_group_name         = azurerm_resource_group.main.name
  enabled_for_disk_encryption = true
  tenant_id                   = data.azurerm_client_config.current.tenant_id
  soft_delete_retention_days  = 7
  purge_protection_enabled    = false
  sku_name                    = "standard"

  access_policy {
    tenant_id = data.azurerm_client_config.current.tenant_id
    object_id = data.azurerm_client_config.current.object_id

    key_permissions = [
      "Get", "List", "Create", "Update", "Delete", "Purge", "Recover"
    ]

    secret_permissions = [
      "Get", "List", "Set", "Delete", "Purge", "Recover"
    ]

    certificate_permissions = [
      "Get", "List", "Create", "Update", "Delete", "Purge", "Recover"
    ]
  }

  access_policy {
    tenant_id = data.azurerm_client_config.current.tenant_id
    object_id = azurerm_user_assigned_identity.main.principal_id

    key_permissions = [
      "Get", "List"
    ]

    secret_permissions = [
      "Get", "List"
    ]

    certificate_permissions = [
      "Get", "List"
    ]
  }

  tags = var.labels
}

resource "random_string" "kv_suffix" {
  length  = 8
  special = false
  upper   = false
}

# Container Registry
resource "azurerm_container_registry" "main" {
  name                = "${var.prefix}cr${random_string.cr_suffix.result}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  sku                 = "Standard"
  admin_enabled       = true
  
  tags = var.labels
}

resource "random_string" "cr_suffix" {
  length  = 8
  special = false
  upper   = false
}

# Role assignments for Managed Identity
resource "azurerm_role_assignment" "identity_contributor" {
  scope                = azurerm_resource_group.main.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.main.principal_id
}

resource "azurerm_role_assignment" "identity_storage_contributor" {
  scope                = azurerm_resource_group.main.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.main.principal_id
}

resource "azurerm_role_assignment" "identity_acr_pull" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.main.principal_id
}

resource "azurerm_role_assignment" "identity_acr_push" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPush"
  principal_id         = azurerm_user_assigned_identity.main.principal_id
}

# Secrets

# Cloudflare API Token
resource "azurerm_key_vault_secret" "cloudflare_api_token" {
  name         = "${var.prefix}cloudflare-api-token"
  value        = "placeholder-update-in-portal"
  key_vault_id = azurerm_key_vault.main.id

  lifecycle {
    ignore_changes = [value]
  }
}

# Consul ACL Token
resource "random_uuid" "consul_acl_token" {}

resource "azurerm_key_vault_secret" "consul_acl_token" {
  name         = "${var.prefix}consul-acl-token"
  value        = random_uuid.consul_acl_token.result
  key_vault_id = azurerm_key_vault.main.id
}

# Nomad ACL Token
resource "random_uuid" "nomad_acl_token" {}

resource "azurerm_key_vault_secret" "nomad_acl_token" {
  name         = "${var.prefix}nomad-acl-token"
  value        = random_uuid.nomad_acl_token.result
  key_vault_id = azurerm_key_vault.main.id
}

# Analytics Collector Host
resource "azurerm_key_vault_secret" "analytics_collector_host" {
  name         = "${var.prefix}analytics-collector-host"
  value        = "placeholder-update-in-portal"
  key_vault_id = azurerm_key_vault.main.id

  lifecycle {
    ignore_changes = [value]
  }
}

# Analytics Collector API Token
resource "azurerm_key_vault_secret" "analytics_collector_api_token" {
  name         = "${var.prefix}analytics-collector-api-token"
  value        = "placeholder-update-in-portal"
  key_vault_id = azurerm_key_vault.main.id

  lifecycle {
    ignore_changes = [value]
  }
}

# LaunchDarkly API Key
resource "azurerm_key_vault_secret" "launch_darkly_api_key" {
  name         = "${var.prefix}launch-darkly-api-key"
  value        = "placeholder-update-in-portal"
  key_vault_id = azurerm_key_vault.main.id

  lifecycle {
    ignore_changes = [value]
  }
}