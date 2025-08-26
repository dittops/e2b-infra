variable "resource_group_name" {
  description = "Name of the Azure resource group"
  type        = string
}

variable "location" {
  description = "Azure location for resources"
  type        = string
}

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