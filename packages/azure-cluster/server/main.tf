terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.115.0"
    }
  }
}

# Get the latest Ubuntu Server image
data "azurerm_platform_image" "ubuntu" {
  location  = var.location
  publisher = "Canonical"
  offer     = "0001-com-ubuntu-server-jammy"
  sku       = "22_04-lts-gen2"
}

# Load balancer for Nomad health checks
resource "azurerm_lb" "nomad" {
  name                = "${var.cluster_name}-nomad-lb"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "Standard"

  frontend_ip_configuration {
    name                          = "nomad-frontend"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = "Dynamic"
  }

  tags = var.labels
}

resource "azurerm_lb_backend_address_pool" "nomad" {
  loadbalancer_id = azurerm_lb.nomad.id
  name            = "nomad-backend-pool"
}

resource "azurerm_lb_probe" "nomad_health" {
  loadbalancer_id     = azurerm_lb.nomad.id
  name                = "nomad-health-probe"
  protocol            = "Http"
  port                = var.nomad_port
  request_path        = "/v1/agent/health"
  interval_in_seconds = 5
  number_of_probes    = 2
}

resource "azurerm_lb_rule" "nomad" {
  loadbalancer_id                = azurerm_lb.nomad.id
  name                           = "nomad-rule"
  protocol                       = "Tcp"
  frontend_port                  = var.nomad_port
  backend_port                   = var.nomad_port
  frontend_ip_configuration_name = "nomad-frontend"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.nomad.id]
  probe_id                       = azurerm_lb_probe.nomad_health.id
}

# VM Scale Set for server nodes
resource "azurerm_linux_virtual_machine_scale_set" "server" {
  name                = "${var.cluster_name}-vmss"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = var.vm_size
  instances           = var.cluster_size
  
  admin_username                  = "azureuser"
  disable_password_authentication = true
  
  admin_ssh_key {
    username   = "azureuser"
    public_key = file("~/.ssh/id_rsa.pub") # You should pass this as a variable in production
  }

  source_image_reference {
    publisher = data.azurerm_platform_image.ubuntu.publisher
    offer     = data.azurerm_platform_image.ubuntu.offer
    sku       = data.azurerm_platform_image.ubuntu.sku
    version   = "latest"
  }

  os_disk {
    storage_account_type = var.root_volume_disk_type
    caching              = "ReadWrite"
    disk_size_gb         = var.root_volume_disk_size_gb
  }

  network_interface {
    name                      = "server-nic"
    primary                   = true
    network_security_group_id = var.nsg_id

    ip_configuration {
      name                                   = "internal"
      primary                                = true
      subnet_id                              = var.subnet_id
      load_balancer_backend_address_pool_ids = [azurerm_lb_backend_address_pool.nomad.id]
      
      public_ip_address {
        name = "server-pip"
      }
    }
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [var.managed_identity_id]
  }

  custom_data = base64encode(templatefile("${path.module}/../scripts/start-server-azure.sh", {
    NUM_SERVERS                  = var.cluster_size
    CLUSTER_TAG_NAME             = var.cluster_tag_name
    STORAGE_ACCOUNT_NAME         = var.storage_account_name
    NOMAD_TOKEN_SECRET_ID        = var.nomad_acl_token_secret
    CONSUL_TOKEN_SECRET_ID       = var.consul_acl_token_secret
    CONSUL_GOSSIP_KEY_SECRET_ID  = var.consul_gossip_encryption_key
    KEY_VAULT_NAME               = split("/", var.key_vault_id)[8]
  }))

  health_probe_id = azurerm_lb_probe.nomad_health.id
  
  automatic_instance_repair {
    enabled      = true
    grace_period = "PT30M"
  }

  upgrade_mode = "Manual"

  tags = merge(
    var.labels,
    {
      cluster-type = "server"
      cluster-name = var.cluster_name
      cluster-tag  = var.cluster_tag_name
    }
  )

  lifecycle {
    ignore_changes = [instances]
  }
}