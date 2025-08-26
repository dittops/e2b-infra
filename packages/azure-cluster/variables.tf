variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string
}

variable "resource_group_name" {
  description = "Azure resource group name"
  type        = string
}

variable "location" {
  description = "Azure location"
  type        = string
}

variable "key_vault_id" {
  description = "Azure Key Vault ID"
  type        = string
}

variable "managed_identity_id" {
  description = "Managed Identity ID for VMs"
  type        = string
}

variable "cloudflare_api_token_secret_id" {
  description = "Key Vault secret ID for Cloudflare API token"
  type        = string
}

# Cluster names
variable "server_cluster_name" {
  description = "Name for server cluster"
  type        = string
  default     = "server"
}

variable "client_cluster_name" {
  description = "Name for client cluster"
  type        = string
  default     = "client"
}

variable "cluster_tag_name" {
  description = "Tag name for cluster identification"
  type        = string
  default     = "e2b-cluster"
}

# Cluster sizes
variable "server_cluster_size" {
  description = "Number of server instances"
  type        = number
}

variable "client_cluster_size" {
  description = "Number of client instances"
  type        = number
}

variable "client_cluster_size_max" {
  description = "Maximum number of client instances for auto-scaling"
  type        = number
}

variable "api_cluster_size" {
  description = "Number of API instances"
  type        = number
}

variable "build_cluster_size" {
  description = "Number of build instances"
  type        = number
}

variable "clickhouse_cluster_size" {
  description = "Number of ClickHouse instances"
  type        = number
}

# VM sizes
variable "server_machine_size" {
  description = "Azure VM size for server instances"
  type        = string
}

variable "client_machine_size" {
  description = "Azure VM size for client instances"
  type        = string
}

variable "api_machine_size" {
  description = "Azure VM size for API instances"
  type        = string
}

variable "build_machine_size" {
  description = "Azure VM size for build instances"
  type        = string
}

variable "clickhouse_machine_size" {
  description = "Azure VM size for ClickHouse instances"
  type        = string
}

# Disk sizes
variable "client_cluster_cache_disk_size_gb" {
  description = "Cache disk size for client instances"
  type        = number
}

variable "build_cluster_root_disk_size_gb" {
  description = "Root disk size for build instances"
  type        = number
}

variable "build_cluster_cache_disk_size_gb" {
  description = "Cache disk size for build instances"
  type        = number
}

# Network
variable "domain_name" {
  description = "Primary domain name"
  type        = string
}

variable "additional_domains" {
  description = "Additional domain names"
  type        = list(string)
  default     = []
}

variable "additional_api_services" {
  description = "Additional API services configuration"
  type        = list(any)
  default     = []
}

# Ports
variable "api_port" {
  type = object({
    port        = number
    name        = string
    health_path = string
  })
}

variable "edge_proxy_port" {
  type    = number
  default = 49983
}

variable "edge_api_port" {
  type    = number
  default = 49982
}

variable "docker_reverse_proxy_port" {
  type = object({
    port        = number
    name        = string
    health_path = string
  })
}

variable "nomad_port" {
  type = number
}

variable "orchestrator_port" {
  type    = number
  default = 5008
}

variable "orchestrator_proxy_port" {
  type    = number
  default = 5009
}

variable "logs_proxy_port" {
  type = object({
    port = number
    name = string
  })
}

variable "logs_health_proxy_port" {
  type = object({
    port        = number
    health_path = string
  })
}

# Storage
variable "cluster_setup_storage_name" {
  description = "Storage account name for cluster setup files"
  type        = string
}

variable "docker_contexts_storage_name" {
  type = string
}

variable "fc_env_pipeline_storage_name" {
  type = string
}

variable "fc_kernels_storage_name" {
  type = string
}

variable "fc_versions_storage_name" {
  type = string
}

# File share
variable "file_share_enabled" {
  description = "Enable Azure Files for shared storage"
  type        = bool
  default     = false
}

variable "file_share_tier" {
  description = "Azure Files tier"
  type        = string
  default     = "Standard"
}

variable "file_share_quota_gb" {
  description = "File share quota in GB"
  type        = number
  default     = 100
}

# ClickHouse
variable "clickhouse_job_constraint_prefix" {
  type    = string
  default = "clickhouse"
}

variable "clickhouse_node_pool" {
  type    = string
  default = "default"
}

variable "clickhouse_health_port" {
  type    = number
  default = 8123
}

# Secrets
variable "consul_acl_token_secret" {
  description = "Key Vault secret ID for Consul ACL token"
  type        = string
}

variable "nomad_acl_token_secret" {
  description = "Key Vault secret ID for Nomad ACL token"
  type        = string
}

# Labels
variable "labels" {
  description = "Tags to apply to resources"
  type        = map(string)
  default     = {}
}

variable "prefix" {
  description = "Prefix for resource names"
  type        = string
  default     = ""
}