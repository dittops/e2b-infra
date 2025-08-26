variable "kubeconfig_path" {
  description = "Path to the kubeconfig file for K3s cluster"
  type        = string
  default     = "~/.kube/config"
}

variable "kubeconfig_context" {
  description = "Kubernetes context to use from kubeconfig"
  type        = string
  default     = "default"
}

variable "namespace" {
  description = "Main namespace for the application"
  type        = string
  default     = "e2b-infra"
}

variable "environment" {
  description = "Environment name (dev, staging, production)"
  type        = string
  default     = "dev"
}

variable "cluster_name" {
  description = "Name of the K3s cluster"
  type        = string
  default     = "k3s-cluster"
}

variable "region" {
  description = "Region/location identifier for the cluster"
  type        = string
  default     = "local"
}

variable "labels" {
  description = "Labels to apply to all resources"
  type        = map(string)
  default = {
    "managed-by" = "terraform"
    "project"    = "e2b-infra"
  }
}

variable "prefix" {
  description = "Prefix for resource names"
  type        = string
  default     = "e2b-"
}

# API Service Configuration
variable "api_replicas" {
  description = "Number of API service replicas"
  type        = number
  default     = 2
}

variable "api_resources" {
  description = "Resource requirements for API pods"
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
      cpu    = "500m"
    }
    limits = {
      memory = "1Gi"
      cpu    = "1000m"
    }
  }
}

# Build Service Configuration
variable "build_replicas" {
  description = "Number of build service replicas"
  type        = number
  default     = 2
}

variable "build_resources" {
  description = "Resource requirements for build pods"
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
      memory = "2Gi"
      cpu    = "1000m"
    }
    limits = {
      memory = "4Gi"
      cpu    = "2000m"
    }
  }
}

# Orchestrator Configuration
variable "orchestrator_replicas" {
  description = "Number of orchestrator replicas"
  type        = number
  default     = 1
}

variable "orchestrator_resources" {
  description = "Resource requirements for orchestrator pods"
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
      memory = "1Gi"
      cpu    = "1000m"
    }
    limits = {
      memory = "2Gi"
      cpu    = "2000m"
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
  description = "Resource requirements for ClickHouse pods"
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
  description = "Resource requirements for Redis pods"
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

# Storage Configuration
variable "storage_class" {
  description = "Storage class to use for persistent volumes"
  type        = string
  default     = "local-path"
}

variable "nfs_enabled" {
  description = "Enable NFS provisioner for shared storage"
  type        = bool
  default     = true
}

variable "nfs_storage_size" {
  description = "Size of the NFS storage"
  type        = string
  default     = "100Gi"
}

# Monitoring Configuration
variable "monitoring_enabled" {
  description = "Enable monitoring stack (Prometheus, Grafana)"
  type        = bool
  default     = true
}

variable "loki_enabled" {
  description = "Enable Loki for log aggregation"
  type        = bool
  default     = true
}

variable "loki_storage_size" {
  description = "Storage size for Loki PVC"
  type        = string
  default     = "50Gi"
}

# Ingress Configuration
variable "ingress_enabled" {
  description = "Enable ingress controller"
  type        = bool
  default     = true
}

variable "ingress_class" {
  description = "Ingress class to use"
  type        = string
  default     = "traefik"
}

variable "domain" {
  description = "Base domain for services"
  type        = string
  default     = "local.e2b.dev"
}

variable "tls_enabled" {
  description = "Enable TLS for ingress"
  type        = bool
  default     = false
}

# Image Configuration
variable "image_registry" {
  description = "Container image registry"
  type        = string
  default     = "localhost:5000"
}

variable "image_tag" {
  description = "Container image tag"
  type        = string
  default     = "latest"
}

variable "image_pull_policy" {
  description = "Image pull policy for pods"
  type        = string
  default     = "Always"
}

variable "image_pull_secrets" {
  description = "List of image pull secrets"
  type        = list(string)
  default     = []
}

# Node Configuration
variable "node_selector" {
  description = "Node selector for pod placement"
  type        = map(string)
  default     = {}
}

variable "tolerations" {
  description = "Tolerations for pod placement"
  type = list(object({
    key      = string
    operator = string
    value    = string
    effect   = string
  }))
  default = []
}

# Backup Configuration
variable "backup_enabled" {
  description = "Enable backup solution"
  type        = bool
  default     = false
}

variable "backup_schedule" {
  description = "Cron schedule for backups"
  type        = string
  default     = "0 2 * * *"
}

variable "backup_retention_days" {
  description = "Number of days to retain backups"
  type        = number
  default     = 30
}