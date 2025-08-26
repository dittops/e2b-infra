variable "environment" {
  description = "Environment name"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group name"
  type        = string
}

variable "location" {
  description = "Azure location"
  type        = string
}

variable "cluster_name" {
  description = "Name of the server cluster"
  type        = string
}

variable "vm_size" {
  description = "Azure VM size"
  type        = string
}

variable "cluster_size" {
  description = "Number of server instances"
  type        = number
}

variable "subnet_id" {
  description = "Subnet ID for the VMs"
  type        = string
}

variable "nsg_id" {
  description = "Network Security Group ID"
  type        = string
}

variable "managed_identity_id" {
  description = "Managed Identity ID"
  type        = string
}

variable "key_vault_id" {
  description = "Key Vault ID"
  type        = string
}

variable "cluster_tag_name" {
  description = "Tag for cluster identification"
  type        = string
}

variable "storage_account_name" {
  description = "Storage account for setup scripts"
  type        = string
}

variable "nomad_port" {
  description = "Nomad service port"
  type        = number
}

variable "consul_acl_token_secret" {
  description = "Consul ACL token secret ID"
  type        = string
}

variable "nomad_acl_token_secret" {
  description = "Nomad ACL token secret ID"
  type        = string
}

variable "consul_gossip_encryption_key" {
  description = "Consul gossip encryption key secret ID"
  type        = string
}

variable "root_volume_disk_type" {
  description = "OS disk storage type"
  type        = string
  default     = "Premium_LRS"
}

variable "root_volume_disk_size_gb" {
  description = "OS disk size in GB"
  type        = number
  default     = 50
}

variable "labels" {
  description = "Tags to apply to resources"
  type        = map(string)
  default     = {}
}