terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.115.0"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "4.19.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "3.5.1"
    }
  }
}

locals {
  nfs_mount_path   = "/orchestrator/shared-store"
  nfs_mount_subdir = "chunks-cache"
  
  # Azure equivalent of GCP metadata service
  imds_url = "http://169.254.169.254/metadata/instance"
}

# Consul gossip encryption key
resource "azurerm_key_vault_secret" "consul_gossip_encryption_key" {
  name         = "${var.prefix}consul-gossip-key"
  value        = random_id.consul_gossip_encryption_key.b64_std
  key_vault_id = var.key_vault_id
}

resource "random_id" "consul_gossip_encryption_key" {
  byte_length = 32
}

# Consul DNS request token
resource "azurerm_key_vault_secret" "consul_dns_request_token" {
  name         = "${var.prefix}consul-dns-request-token"
  value        = random_uuid.consul_dns_request_token.result
  key_vault_id = var.key_vault_id
}

resource "random_uuid" "consul_dns_request_token" {}

# Upload startup scripts to storage
resource "azurerm_storage_blob" "setup_scripts" {
  for_each               = fileset("${path.module}/scripts", "*.sh")
  name                   = "scripts/${each.value}"
  storage_account_name   = var.cluster_setup_storage_name
  container_name         = "setup"
  type                   = "Block"
  source                 = "${path.module}/scripts/${each.value}"
}

# Virtual Network
resource "azurerm_virtual_network" "main" {
  name                = "${var.prefix}vnet"
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = ["10.0.0.0/16"]
  
  tags = var.labels
}

# Subnets
resource "azurerm_subnet" "server" {
  name                 = "${var.prefix}server-subnet"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.0.1.0/24"]
}

resource "azurerm_subnet" "client" {
  name                 = "${var.prefix}client-subnet"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.0.2.0/24"]
}

resource "azurerm_subnet" "api" {
  name                 = "${var.prefix}api-subnet"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.0.3.0/24"]
}

resource "azurerm_subnet" "build" {
  name                 = "${var.prefix}build-subnet"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.0.4.0/24"]
}

resource "azurerm_subnet" "clickhouse" {
  name                 = "${var.prefix}clickhouse-subnet"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.0.5.0/24"]
}

resource "azurerm_subnet" "appgw" {
  name                 = "${var.prefix}appgw-subnet"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.0.6.0/24"]
}

# Network Security Groups
resource "azurerm_network_security_group" "cluster" {
  name                = "${var.prefix}cluster-nsg"
  location            = var.location
  resource_group_name = var.resource_group_name
  
  # Allow internal communication
  security_rule {
    name                       = "allow-internal"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "10.0.0.0/16"
    destination_address_prefix = "*"
  }
  
  # Allow health probes from Azure Load Balancer
  security_rule {
    name                       = "allow-health-probes"
    priority                   = 200
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "AzureLoadBalancer"
    destination_address_prefix = "*"
  }
  
  # SSH access (restricted in production)
  security_rule {
    name                       = "allow-ssh"
    priority                   = 300
    direction                  = "Inbound"
    access                     = var.environment == "dev" ? "Allow" : "Deny"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = var.environment == "dev" ? "*" : "AzureBastion"
    destination_address_prefix = "*"
  }
  
  tags = var.labels
}

# Server cluster
module "server_cluster" {
  source = "./server"
  
  cluster_name        = "${var.prefix}${var.server_cluster_name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  
  cluster_size   = var.server_cluster_size
  vm_size        = var.server_machine_size
  subnet_id      = azurerm_subnet.server.id
  nsg_id         = azurerm_network_security_group.cluster.id
  
  managed_identity_id = var.managed_identity_id
  key_vault_id        = var.key_vault_id
  
  consul_acl_token_secret       = var.consul_acl_token_secret
  nomad_acl_token_secret        = var.nomad_acl_token_secret
  consul_gossip_encryption_key = azurerm_key_vault_secret.consul_gossip_encryption_key.id
  
  cluster_tag_name     = var.cluster_tag_name
  storage_account_name = var.cluster_setup_storage_name
  nomad_port           = var.nomad_port
  environment          = var.environment
  
  labels = var.labels
}

# Client cluster
module "client_cluster" {
  source = "./client"
  
  cluster_name        = "${var.prefix}${var.client_cluster_name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  
  cluster_size     = var.client_cluster_size
  cluster_size_max = var.client_cluster_size_max
  vm_size          = var.client_machine_size
  subnet_id        = azurerm_subnet.client.id
  nsg_id           = azurerm_network_security_group.cluster.id
  
  managed_identity_id = var.managed_identity_id
  key_vault_id        = var.key_vault_id
  
  consul_acl_token_secret = var.consul_acl_token_secret
  cluster_tag_name        = var.cluster_tag_name
  storage_account_name    = var.cluster_setup_storage_name
  
  cache_disk_size_gb = var.client_cluster_cache_disk_size_gb
  environment        = var.environment
  
  labels = var.labels
}

# API cluster
module "api_cluster" {
  source = "./api-cluster"
  
  cluster_name        = "${var.prefix}api"
  resource_group_name = var.resource_group_name
  location            = var.location
  
  cluster_size = var.api_cluster_size
  vm_size      = var.api_machine_size
  subnet_id    = azurerm_subnet.api.id
  nsg_id       = azurerm_network_security_group.cluster.id
  
  managed_identity_id = var.managed_identity_id
  key_vault_id        = var.key_vault_id
  
  consul_acl_token_secret = var.consul_acl_token_secret
  nomad_acl_token_secret  = var.nomad_acl_token_secret
  cluster_tag_name        = var.cluster_tag_name
  storage_account_name    = var.cluster_setup_storage_name
  
  api_port    = var.api_port
  environment = var.environment
  
  labels = var.labels
}

# Build cluster
module "build_cluster" {
  source = "./build-cluster"
  
  cluster_name        = "${var.prefix}build"
  resource_group_name = var.resource_group_name
  location            = var.location
  
  cluster_size = var.build_cluster_size
  vm_size      = var.build_machine_size
  subnet_id    = azurerm_subnet.build.id
  nsg_id       = azurerm_network_security_group.cluster.id
  
  managed_identity_id = var.managed_identity_id
  key_vault_id        = var.key_vault_id
  
  consul_acl_token_secret = var.consul_acl_token_secret
  nomad_acl_token_secret  = var.nomad_acl_token_secret
  cluster_tag_name        = var.cluster_tag_name
  storage_account_name    = var.cluster_setup_storage_name
  
  root_disk_size_gb  = var.build_cluster_root_disk_size_gb
  cache_disk_size_gb = var.build_cluster_cache_disk_size_gb
  environment        = var.environment
  
  labels = var.labels
}

# ClickHouse cluster
module "clickhouse_cluster" {
  source = "./clickhouse-cluster"
  
  cluster_name        = "${var.prefix}clickhouse"
  resource_group_name = var.resource_group_name
  location            = var.location
  
  cluster_size = var.clickhouse_cluster_size
  vm_size      = var.clickhouse_machine_size
  subnet_id    = azurerm_subnet.clickhouse.id
  nsg_id       = azurerm_network_security_group.cluster.id
  
  managed_identity_id = var.managed_identity_id
  key_vault_id        = var.key_vault_id
  
  consul_acl_token_secret = var.consul_acl_token_secret
  nomad_acl_token_secret  = var.nomad_acl_token_secret
  cluster_tag_name        = var.cluster_tag_name
  storage_account_name    = var.cluster_setup_storage_name
  
  environment = var.environment
  
  labels = var.labels
}

# File share for shared storage (equivalent to GCP Filestore)
module "fileshare" {
  count = var.file_share_enabled ? 1 : 0
  
  source = "./fileshare"
  
  resource_group_name = var.resource_group_name
  location            = var.location
  
  storage_account_name = "${var.prefix}share${random_string.share_suffix.result}"
  share_name           = "chunks-cache"
  quota_gb             = var.file_share_quota_gb
  tier                 = var.file_share_tier
  
  subnet_id = azurerm_subnet.server.id
  
  labels = var.labels
}

resource "random_string" "share_suffix" {
  length  = 8
  special = false
  upper   = false
}

# Network module with Application Gateway
module "network" {
  source = "./network"
  
  resource_group_name = var.resource_group_name
  location            = var.location
  
  virtual_network_name = azurerm_virtual_network.main.name
  subnet_id            = azurerm_subnet.appgw.id
  
  domain_name        = var.domain_name
  additional_domains = var.additional_domains
  
  cloudflare_api_token_secret_id = var.cloudflare_api_token_secret_id
  
  api_instance_group_id           = module.api_cluster.vmss_id
  client_instance_group_id         = module.client_cluster.vmss_id
  server_instance_group_id         = module.server_cluster.vmss_id
  build_instance_group_id          = module.build_cluster.vmss_id
  
  api_port                  = var.api_port
  edge_proxy_port           = var.edge_proxy_port
  docker_reverse_proxy_port = var.docker_reverse_proxy_port
  nomad_port                = var.nomad_port
  logs_proxy_port           = var.logs_proxy_port
  logs_health_proxy_port    = var.logs_health_proxy_port
  
  environment = var.environment
  
  labels = var.labels
  prefix = var.prefix
}