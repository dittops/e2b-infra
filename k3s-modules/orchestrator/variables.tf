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
  default     = 1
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

variable "redis_secret_name" {
  description = "Name of the secret containing Redis credentials"
  type        = string
}

variable "config_map_name" {
  description = "Name of the shared config map"
  type        = string
}

variable "storage_class" {
  description = "Storage class for persistent volumes"
  type        = string
  default     = "local-path"
}

variable "storage_size" {
  description = "Size of the persistent volume"
  type        = string
  default     = "50Gi"
}

variable "nfs_enabled" {
  description = "Enable NFS volume mount"
  type        = bool
  default     = false
}

variable "nfs_pvc_name" {
  description = "Name of the NFS PVC"
  type        = string
  default     = ""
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