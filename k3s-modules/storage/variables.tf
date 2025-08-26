variable "prefix" {
  description = "Prefix for resource names"
  type        = string
}

variable "namespace" {
  description = "Kubernetes namespace"
  type        = string
}

variable "labels" {
  description = "Labels to apply to resources"
  type        = map(string)
  default     = {}
}

variable "storage_class" {
  description = "Storage class for persistent volumes"
  type        = string
  default     = "local-path"
}

# Redis Configuration
variable "redis_enabled" {
  description = "Enable Redis deployment"
  type        = bool
  default     = true
}

variable "redis_replicas" {
  description = "Number of Redis replicas"
  type        = number
  default     = 1
}

variable "redis_storage_size" {
  description = "Storage size for Redis PVC"
  type        = string
  default     = "10Gi"
}

variable "redis_resources" {
  description = "Resource requirements for Redis"
  type = object({
    requests = object({
      memory = string
      cpu    = string
    })
    limits = object({
      memory = string
      cpu    = string
    })
  })
  default = {
    requests = {
      memory = "512Mi"
      cpu    = "250m"
    }
    limits = {
      memory = "1Gi"
      cpu    = "500m"
    }
  }
}

# ClickHouse Configuration
variable "clickhouse_enabled" {
  description = "Enable ClickHouse deployment"
  type        = bool
  default     = true
}

variable "clickhouse_replicas" {
  description = "Number of ClickHouse replicas"
  type        = number
  default     = 1
}

variable "clickhouse_storage_size" {
  description = "Storage size for ClickHouse PVC"
  type        = string
  default     = "100Gi"
}

variable "clickhouse_resources" {
  description = "Resource requirements for ClickHouse"
  type = object({
    requests = object({
      memory = string
      cpu    = string
    })
    limits = object({
      memory = string
      cpu    = string
    })
  })
  default = {
    requests = {
      memory = "4Gi"
      cpu    = "2000m"
    }
    limits = {
      memory = "8Gi"
      cpu    = "4000m"
    }
  }
}

variable "clickhouse_database_name" {
  description = "ClickHouse database name"
  type        = string
  default     = "default"
}