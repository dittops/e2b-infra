output "resource_group_name" {
  value = azurerm_resource_group.main.name
}

output "resource_group_id" {
  value = azurerm_resource_group.main.id
}

output "managed_identity_id" {
  value = azurerm_user_assigned_identity.main.id
}

output "managed_identity_client_id" {
  value = azurerm_user_assigned_identity.main.client_id
}

output "managed_identity_principal_id" {
  value = azurerm_user_assigned_identity.main.principal_id
}

output "key_vault_id" {
  value = azurerm_key_vault.main.id
}

output "key_vault_uri" {
  value = azurerm_key_vault.main.vault_uri
}

output "container_registry_id" {
  value = azurerm_container_registry.main.id
}

output "container_registry_login_server" {
  value = azurerm_container_registry.main.login_server
}

output "container_registry_admin_username" {
  value = azurerm_container_registry.main.admin_username
}

output "container_registry_admin_password" {
  value     = azurerm_container_registry.main.admin_password
  sensitive = true
}

output "orchestration_repository_name" {
  value = "${azurerm_container_registry.main.login_server}/orchestration"
}

# Secret outputs
output "cloudflare_api_token_secret_id" {
  value = azurerm_key_vault_secret.cloudflare_api_token.id
}

output "consul_acl_token_secret" {
  value = azurerm_key_vault_secret.consul_acl_token.id
}

output "nomad_acl_token_secret" {
  value = azurerm_key_vault_secret.nomad_acl_token.id
}

output "analytics_collector_host_secret_name" {
  value = azurerm_key_vault_secret.analytics_collector_host.name
}

output "analytics_collector_api_token_secret_name" {
  value = azurerm_key_vault_secret.analytics_collector_api_token.name
}

output "launch_darkly_api_key_secret_version" {
  value = {
    secret = azurerm_key_vault_secret.launch_darkly_api_key.name
  }
}