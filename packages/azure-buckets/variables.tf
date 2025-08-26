variable "resource_group_name" {
  description = "Name of the Azure resource group"
  type        = string
}

variable "location" {
  description = "Azure location for resources"
  type        = string
}

variable "storage_account_name_prefix" {
  description = "Prefix for storage account names"
  type        = string
}

variable "managed_identity_id" {
  description = "The principal ID of the managed identity"
  type        = string
}

variable "fc_template_storage_name" {
  description = "Name of the container for FC templates"
  type        = string
}

variable "labels" {
  description = "Tags to apply to resources"
  type        = map(string)
  default     = {}
}

variable "is_production" {
  description = "Whether this is a production environment"
  type        = bool
  default     = false
}