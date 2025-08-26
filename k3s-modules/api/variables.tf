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

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "replicas" {
  description = "Number of replicas"
  type        = number
  default     = 2
}

variable "min_replicas" {
  description = "Minimum number of replicas for HPA"
  type        = number
  default     = 2
}

variable "max_replicas" {
  description = "Maximum number of replicas for HPA"
  type        = number
  default     = 10
}

variable "resources" {
  description = "Resource requirements"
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
}

variable "image_registry" {
  description = "Container image registry"
  type        = string
}

variable "image_tag" {
  description = "Container image tag"
  type        = string
  default     = "latest"
}

variable "image_pull_policy" {
  description = "Image pull policy"
  type        = string
  default     = "IfNotPresent"
}

variable "service_account_name" {
  description = "Service account name"
  type        = string
}

variable "database_secret_name" {
  description = "Name of the secret containing database credentials"
  type        = string
}

variable "redis_secret_name" {
  description = "Name of the secret containing Redis credentials"
  type        = string
}

variable "clickhouse_secret_name" {
  description = "Name of the secret containing ClickHouse credentials"
  type        = string
}

variable "config_map_name" {
  description = "Name of the shared config map"
  type        = string
}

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

variable "ingress_enabled" {
  description = "Enable ingress"
  type        = bool
  default     = false
}

variable "ingress_class" {
  description = "Ingress class"
  type        = string
  default     = "nginx"
}

variable "domain" {
  description = "Base domain"
  type        = string
}

variable "tls_enabled" {
  description = "Enable TLS"
  type        = bool
  default     = false
}

variable "cluster_issuer" {
  description = "Cert-manager cluster issuer"
  type        = string
  default     = "letsencrypt-prod"
}

variable "features" {
  description = "Feature flags"
  type        = map(bool)
  default     = {}
}