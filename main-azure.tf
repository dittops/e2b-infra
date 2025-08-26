terraform {
  required_version = ">= 1.5.0, < 1.6.0"
  backend "azurerm" {
    resource_group_name  = "terraform-state-rg"
    storage_account_name = "terraformstate"
    container_name       = "tfstate"
    key                  = "terraform/orchestration/state"
  }
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.115.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 2.53.0"
    }
    docker = {
      source  = "kreuzwerker/docker"
      version = "3.0.2"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "4.19.0"
    }
    nomad = {
      source  = "hashicorp/nomad"
      version = "2.1.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "3.5.1"
    }
    grafana = {
      source  = "grafana/grafana"
      version = "3.18.3"
    }
  }
}

provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy = true
    }
  }
  subscription_id = var.azure_subscription_id
}

provider "azuread" {
  tenant_id = var.azure_tenant_id
}

data "azurerm_client_config" "current" {}

provider "docker" {
  registry_auth {
    address  = "${var.azure_registry_name}.azurecr.io"
    username = var.azure_registry_username
    password = var.azure_registry_password
  }
}

module "azure_init" {
  source = "./packages/azure-init"

  resource_group_name = var.azure_resource_group_name
  location            = var.azure_location
  labels              = var.labels
  prefix              = var.prefix
}

module "azure_buckets" {
  source = "./packages/azure-buckets"

  resource_group_name         = module.azure_init.resource_group_name
  location                    = var.azure_location
  storage_account_name_prefix = var.prefix
  managed_identity_id         = module.azure_init.managed_identity_id
  
  fc_template_storage_name = (var.template_storage_name != "" ?
    var.template_storage_name : "${var.prefix}templates")
  
  labels = var.labels
}

module "azure_cluster" {
  source = "./packages/azure-cluster"

  environment = var.environment

  resource_group_name = module.azure_init.resource_group_name
  location            = var.azure_location
  key_vault_id        = module.azure_init.key_vault_id
  managed_identity_id = module.azure_init.managed_identity_id

  cloudflare_api_token_secret_id = module.azure_init.cloudflare_api_token_secret_id

  client_cluster_size_max          = var.client_cluster_size_max
  client_cluster_cache_disk_size_gb = var.client_cluster_cache_disk_size_gb
  build_cluster_root_disk_size_gb   = var.build_cluster_root_disk_size_gb
  build_cluster_cache_disk_size_gb  = var.build_cluster_cache_disk_size_gb

  api_cluster_size        = var.api_cluster_size
  build_cluster_size      = var.build_cluster_size
  clickhouse_cluster_size = var.clickhouse_cluster_size
  client_cluster_size     = var.client_cluster_size
  server_cluster_size     = var.server_cluster_size

  server_machine_size     = var.server_machine_size
  client_machine_size     = var.client_machine_size
  api_machine_size        = var.api_machine_size
  build_machine_size      = var.build_machine_size
  clickhouse_machine_size = var.clickhouse_machine_size

  logs_health_proxy_port = var.logs_health_proxy_port
  logs_proxy_port        = var.logs_proxy_port

  edge_api_port                = var.edge_api_port
  edge_proxy_port              = var.edge_proxy_port
  api_port                     = var.api_port
  docker_reverse_proxy_port    = var.docker_reverse_proxy_port
  nomad_port                   = var.nomad_port
  domain_name                  = var.domain_name
  additional_domains = (var.additional_domains != "" ?
    [for item in split(",", var.additional_domains) : trimspace(item)] : [])

  additional_api_services = (var.additional_api_services_json != "" ?
    jsondecode(var.additional_api_services_json) :
    [])

  docker_contexts_storage_name = module.azure_buckets.envs_docker_context_storage_name
  cluster_setup_storage_name   = module.azure_buckets.cluster_setup_storage_name
  fc_env_pipeline_storage_name = module.azure_buckets.fc_env_pipeline_storage_name
  fc_kernels_storage_name      = module.azure_buckets.fc_kernels_storage_name
  fc_versions_storage_name     = module.azure_buckets.fc_versions_storage_name

  clickhouse_job_constraint_prefix = var.clickhouse_job_constraint_prefix
  clickhouse_node_pool             = var.clickhouse_node_pool
  clickhouse_health_port           = var.clickhouse_health_port

  consul_acl_token_secret = module.azure_init.consul_acl_token_secret
  nomad_acl_token_secret  = module.azure_init.nomad_acl_token_secret

  file_share_enabled     = var.file_share_enabled
  file_share_tier        = var.file_share_tier
  file_share_quota_gb    = var.file_share_quota_gb

  labels = var.labels
  prefix = var.prefix
}

module "azure_api" {
  source = "./packages/azure-api"

  resource_group_name = module.azure_init.resource_group_name
  location            = var.azure_location
  key_vault_id        = module.azure_init.key_vault_id
  managed_identity_id = module.azure_init.managed_identity_id

  labels = var.labels
  prefix = var.prefix
}

module "azure_docker_reverse_proxy" {
  source = "./packages/azure-docker-reverse-proxy"

  custom_envs_repository_name = module.azure_api.custom_envs_repository_name

  prefix = var.prefix
}

module "azure_client_proxy" {
  source = "./packages/azure-client-proxy"

  prefix              = var.prefix
  resource_group_name = module.azure_init.resource_group_name
  location            = var.azure_location
}

module "nomad" {
  source = "./packages/nomad"

  prefix                    = var.prefix
  azure_resource_group_name = module.azure_init.resource_group_name
  azure_location            = var.azure_location
  azure_subscription_id     = var.azure_subscription_id
  client_machine_size       = var.client_machine_size

  consul_acl_token_secret       = module.azure_init.consul_acl_token_secret
  nomad_acl_token_secret        = module.azure_init.nomad_acl_token_secret
  nomad_port                    = var.nomad_port
  otel_tracing_print            = var.otel_tracing_print
  orchestration_repository_name = module.azure_init.orchestration_repository_name

  # Clickhouse
  clickhouse_resources_cpu_count   = var.clickhouse_resources_cpu_count
  clickhouse_resources_memory_mb   = var.clickhouse_resources_memory_mb
  clickhouse_database              = var.clickhouse_database_name
  clickhouse_backups_storage_name  = module.azure_buckets.clickhouse_backups_storage_name
  clickhouse_server_count          = var.clickhouse_cluster_size
  clickhouse_server_port           = var.clickhouse_server_service_port
  clickhouse_job_constraint_prefix = var.clickhouse_job_constraint_prefix
  clickhouse_node_pool             = var.clickhouse_node_pool

  # API
  api_machine_count                         = var.api_cluster_size
  logs_collector_public_ip                  = module.azure_cluster.logs_proxy_ip
  api_port                                  = var.api_port
  environment                               = var.environment
  api_secret                                = module.azure_api.api_secret
  custom_envs_repository_name               = module.azure_api.custom_envs_repository_name
  postgres_connection_string_secret_name    = module.azure_api.postgres_connection_string_secret_name
  supabase_jwt_secrets_secret_name          = module.azure_api.supabase_jwt_secrets_secret_name
  posthog_api_key_secret_name               = module.azure_api.posthog_api_key_secret_name
  analytics_collector_host_secret_name      = module.azure_init.analytics_collector_host_secret_name
  analytics_collector_api_token_secret_name = module.azure_init.analytics_collector_api_token_secret_name
  api_admin_token                           = module.azure_api.api_admin_token
  redis_url_secret_version                  = module.azure_api.redis_url_secret_version
  sandbox_access_token_hash_seed            = module.azure_api.sandbox_access_token_hash_seed

  # Client Proxy
  client_proxy_count               = var.client_proxy_count
  client_proxy_resources_cpu_count = var.client_proxy_resources_cpu_count
  client_proxy_resources_memory_mb = var.client_proxy_resources_memory_mb

  edge_proxy_port = var.edge_proxy_port
  edge_api_port   = var.edge_api_port
  edge_api_secret = module.azure_client_proxy.edge_api_secret

  domain_name = var.domain_name

  # Telemetry
  logs_health_proxy_port = var.logs_health_proxy_port
  logs_proxy_port        = var.logs_proxy_port

  # Logs
  loki_resources_memory_mb = var.loki_resources_memory_mb
  loki_resources_cpu_count = var.loki_resources_cpu_count

  loki_storage_name = module.azure_buckets.loki_storage_name
  loki_service_port = var.loki_service_port

  # Otel Collector
  otel_collector_resources_memory_mb = var.otel_collector_resources_memory_mb
  otel_collector_resources_cpu_count = var.otel_collector_resources_cpu_count

  # Docker reverse proxy
  docker_reverse_proxy_port                = var.docker_reverse_proxy_port
  docker_reverse_proxy_service_account_key = module.azure_docker_reverse_proxy.docker_reverse_proxy_service_account_key

  # Orchestrator
  allow_sandbox_internet      = var.allow_sandbox_internet
  orchestrator_port           = var.orchestrator_port
  orchestrator_proxy_port     = var.orchestrator_proxy_port
  fc_env_pipeline_storage_name = module.azure_buckets.fc_env_pipeline_storage_name
  envd_timeout                = var.envd_timeout

  # Template manager
  template_manager_port          = var.template_manager_port
  template_storage_name          = module.azure_buckets.fc_template_storage_name
  build_cache_storage_name       = module.azure_buckets.fc_build_cache_storage_name
  template_manager_machine_count = var.build_cluster_size

  # Redis
  redis_port = var.redis_port

  launch_darkly_api_key_secret_name = module.azure_init.launch_darkly_api_key_secret_version.secret

  # File share
  shared_chunk_cache_path = module.azure_cluster.shared_chunk_cache_path
}

module "azure_redis" {
  source = "./terraform/azure-redis"
  count  = var.redis_managed ? 1 : 0

  resource_group_name = module.azure_init.resource_group_name
  location            = var.azure_location

  prefix = var.prefix

  depends_on = [module.azure_api]
}