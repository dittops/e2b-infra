output "vmss_id" {
  value = azurerm_linux_virtual_machine_scale_set.server.id
}

output "vmss_name" {
  value = azurerm_linux_virtual_machine_scale_set.server.name
}

output "load_balancer_id" {
  value = azurerm_lb.nomad.id
}

output "backend_pool_id" {
  value = azurerm_lb_backend_address_pool.nomad.id
}