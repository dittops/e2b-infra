variable "azure_subscription_id" {
  description = "Azure subscription ID"
  type        = string
}

variable "azure_tenant_id" {
  description = "Azure tenant ID"
  type        = string
}

variable "azure_resource_group_name" {
  description = "Name of the Azure resource group"
  type        = string
}

variable "azure_location" {
  description = "Azure region for resources"
  type        = string
}

variable "azure_registry_name" {
  description = "Name of the Azure Container Registry"
  type        = string
}

variable "azure_registry_username" {
  description = "Username for Azure Container Registry"
  type        = string
}

variable "azure_registry_password" {
  description = "Password for Azure Container Registry"
  type        = string
  sensitive   = true
}

# VM sizes (mapped from GCP machine types)
variable "server_machine_size" {
  description = "Azure VM size for server instances"
  type        = string
  default     = "Standard_D2s_v3"
}

variable "client_machine_size" {
  description = "Azure VM size for client instances"
  type        = string
  default     = "Standard_D2s_v3"
}

variable "api_machine_size" {
  description = "Azure VM size for API instances"
  type        = string
  default     = "Standard_D2s_v3"
}

variable "build_machine_size" {
  description = "Azure VM size for build instances"
  type        = string
  default     = "Standard_D4s_v3"
}

variable "clickhouse_machine_size" {
  description = "Azure VM size for ClickHouse instances"
  type        = string
  default     = "Standard_D2s_v3"
}

# File share configuration (replaces GCP Filestore)
variable "file_share_enabled" {
  description = "Enable Azure Files for shared storage"
  type        = bool
  default     = false
}

variable "file_share_tier" {
  description = "Azure Files tier (Standard, Premium)"
  type        = string
  default     = "Standard"
}

variable "file_share_quota_gb" {
  description = "Azure Files quota in GB"
  type        = number
  default     = 100
}

# Storage configuration
variable "template_storage_name" {
  description = "Name of the container for templates"
  type        = string
  default     = ""
}

# Common variables (shared with GCP implementation)
variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string
}

variable "prefix" {
  description = "Prefix for all resource names"
  type        = string
  default     = ""
}

variable "labels" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}

variable "domain_name" {
  description = "Base domain name for the deployment"
  type        = string
}

variable "additional_domains" {
  description = "Additional domains (comma-separated)"
  type        = string
  default     = ""
}

variable "additional_api_services_json" {
  description = "Additional API services configuration in JSON format"
  type        = string
  default     = ""
}

# Cluster size configuration
variable "server_cluster_size" {
  description = "Number of server instances"
  type        = number
  default     = 1
}

variable "client_cluster_size" {
  description = "Number of client instances"
  type        = number
  default     = 1
}

variable "client_cluster_size_max" {
  description = "Maximum number of client instances for auto-scaling"
  type        = number
  default     = 2
}

variable "api_cluster_size" {
  description = "Number of API instances"
  type        = number
  default     = 1
}

variable "build_cluster_size" {
  description = "Number of build instances"
  type        = number
  default     = 1
}

variable "clickhouse_cluster_size" {
  description = "Number of ClickHouse instances"
  type        = number
  default     = 1
}

# Disk configuration
variable "client_cluster_cache_disk_size_gb" {
  description = "Cache disk size for client instances in GB"
  type        = number
  default     = 100
}

variable "build_cluster_root_disk_size_gb" {
  description = "Root disk size for build instances in GB"
  type        = number
  default     = 100
}

variable "build_cluster_cache_disk_size_gb" {
  description = "Cache disk size for build instances in GB"
  type        = number
  default     = 200
}

# Port configuration
variable "api_port" {
  description = "API service port"
  type = object({
    port        = number
    name        = string
    health_path = string
  })
  default = {
    port        = 3000
    name        = "api"
    health_path = "/health"
  }
}

variable "nomad_port" {
  description = "Nomad service port"
  type        = number
  default     = 4646
}

variable "orchestrator_port" {
  description = "Orchestrator service port"
  type        = number
  default     = 5008
}

variable "orchestrator_proxy_port" {
  description = "Orchestrator proxy port"
  type        = number
  default     = 5009
}

variable "template_manager_port" {
  description = "Template manager port"
  type        = number
  default     = 5010
}

variable "edge_api_port" {
  description = "Edge API port"
  type        = number
  default     = 49982
}

variable "edge_proxy_port" {
  description = "Edge proxy port"
  type        = number
  default     = 49983
}

variable "docker_reverse_proxy_port" {
  description = "Docker reverse proxy port"
  type = object({
    port        = number
    name        = string
    health_path = string
  })
  default = {
    port        = 5000
    name        = "docker-reverse-proxy"
    health_path = "/health"
  }
}

variable "logs_proxy_port" {
  description = "Logs proxy port"
  type = object({
    port = number
    name = string
  })
  default = {
    port = 8080
    name = "logs-proxy"
  }
}

variable "logs_health_proxy_port" {
  description = "Logs health proxy port"
  type = object({
    port        = number
    health_path = string
  })
  default = {
    port        = 8081
    health_path = "/health"
  }
}

variable "loki_service_port" {
  description = "Loki service port"
  type        = number
  default     = 3100
}

variable "redis_port" {
  description = "Redis service port"
  type        = number
  default     = 6379
}

# Resource configuration
variable "client_proxy_count" {
  description = "Number of client proxy instances"
  type        = number
  default     = 1
}

variable "client_proxy_resources_cpu_count" {
  description = "CPU count for client proxy"
  type        = number
  default     = 2
}

variable "client_proxy_resources_memory_mb" {
  description = "Memory in MB for client proxy"
  type        = number
  default     = 4096
}

variable "clickhouse_resources_cpu_count" {
  description = "CPU count for ClickHouse"
  type        = number
  default     = 2
}

variable "clickhouse_resources_memory_mb" {
  description = "Memory in MB for ClickHouse"
  type        = number
  default     = 4096
}

variable "loki_resources_cpu_count" {
  description = "CPU count for Loki"
  type        = number
  default     = 2
}

variable "loki_resources_memory_mb" {
  description = "Memory in MB for Loki"
  type        = number
  default     = 2048
}

variable "otel_collector_resources_cpu_count" {
  description = "CPU count for OTEL collector"
  type        = number
  default     = 1
}

variable "otel_collector_resources_memory_mb" {
  description = "Memory in MB for OTEL collector"
  type        = number
  default     = 1024
}

# Feature flags
variable "allow_sandbox_internet" {
  description = "Allow sandboxes to access the internet"
  type        = bool
  default     = true
}

variable "otel_tracing_print" {
  description = "Enable OTEL tracing print"
  type        = bool
  default     = false
}

variable "redis_managed" {
  description = "Use managed Redis service"
  type        = bool
  default     = false
}

# ClickHouse configuration
variable "clickhouse_database_name" {
  description = "ClickHouse database name"
  type        = string
  default     = "default"
}

variable "clickhouse_server_service_port" {
  description = "ClickHouse server service port"
  type        = number
  default     = 9000
}

variable "clickhouse_job_constraint_prefix" {
  description = "Prefix for ClickHouse job constraints"
  type        = string
  default     = "clickhouse"
}

variable "clickhouse_node_pool" {
  description = "Node pool for ClickHouse instances"
  type        = string
  default     = "default"
}

variable "clickhouse_health_port" {
  description = "ClickHouse health check port"
  type        = number
  default     = 8123
}

# Timeout configuration
variable "envd_timeout" {
  description = "Timeout for envd operations in seconds"
  type        = number
  default     = 30
}