output "storage_account_name" {
  value = azurerm_storage_account.main.name
}

output "storage_account_primary_connection_string" {
  value     = azurerm_storage_account.main.primary_connection_string
  sensitive = true
}

output "loki_storage_name" {
  value = azurerm_storage_container.loki_storage.name
}

output "envs_docker_context_storage_name" {
  value = azurerm_storage_container.envs_docker_context.name
}

output "cluster_setup_storage_name" {
  value = azurerm_storage_container.setup.name
}

output "fc_kernels_storage_name" {
  value = azurerm_storage_container.fc_kernels.name
}

output "fc_versions_storage_name" {
  value = azurerm_storage_container.fc_versions.name
}

output "fc_env_pipeline_storage_name" {
  value = azurerm_storage_container.fc_env_pipeline.name
}

output "clickhouse_backups_storage_name" {
  value = azurerm_storage_container.clickhouse_backups.name
}

output "fc_template_storage_name" {
  value = azurerm_storage_container.fc_templates.name
}

output "fc_build_cache_storage_name" {
  value = azurerm_storage_container.fc_build_cache.name
}

output "public_builds_storage_name" {
  value = var.is_production ? azurerm_storage_container.public_builds[0].name : ""
}