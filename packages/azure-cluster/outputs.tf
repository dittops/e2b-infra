output "virtual_network_id" {
  value = azurerm_virtual_network.main.id
}

output "virtual_network_name" {
  value = azurerm_virtual_network.main.name
}

output "server_subnet_id" {
  value = azurerm_subnet.server.id
}

output "client_subnet_id" {
  value = azurerm_subnet.client.id
}

output "api_subnet_id" {
  value = azurerm_subnet.api.id
}

output "build_subnet_id" {
  value = azurerm_subnet.build.id
}

output "clickhouse_subnet_id" {
  value = azurerm_subnet.clickhouse.id
}

output "cluster_nsg_id" {
  value = azurerm_network_security_group.cluster.id
}

output "server_vmss_id" {
  value = module.server_cluster.vmss_id
}

output "client_vmss_id" {
  value = module.client_cluster.vmss_id
}

output "api_vmss_id" {
  value = module.api_cluster.vmss_id
}

output "build_vmss_id" {
  value = module.build_cluster.vmss_id
}

output "logs_proxy_ip" {
  value = module.network.logs_proxy_ip
}

output "application_gateway_ip" {
  value = module.network.application_gateway_ip
}

output "shared_chunk_cache_path" {
  value = var.file_share_enabled ? "${local.nfs_mount_path}/${local.nfs_mount_subdir}" : ""
}