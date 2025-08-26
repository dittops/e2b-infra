# API Module
module "api" {
  source = "./k3s-modules/api"

  prefix               = var.prefix
  namespace            = kubernetes_namespace.main.metadata[0].name
  labels               = var.labels
  environment          = var.environment
  replicas             = var.api_replicas
  resources            = var.api_resources
  
  image_registry       = var.image_registry
  image_tag            = var.image_tag != "" ? var.image_tag : "latest"
  image_pull_policy    = var.image_pull_policy
  
  service_account_name = kubernetes_service_account.api.metadata[0].name
  
  database_secret_name   = "postgres-credentials"  # Will be created by database module
  redis_secret_name      = module.storage.redis_secret_name
  clickhouse_secret_name = module.storage.clickhouse_secret_name
  config_map_name        = kubernetes_config_map.shared_config.metadata[0].name
  
  node_selector = var.node_selector
  tolerations   = var.tolerations
  
  ingress_enabled = var.ingress_enabled
  ingress_class   = var.ingress_class
  domain          = var.domain
  tls_enabled     = var.tls_enabled
}

# Orchestrator Module  
module "orchestrator" {
  source = "./k3s-modules/orchestrator"

  prefix               = var.prefix
  namespace            = kubernetes_namespace.main.metadata[0].name
  labels               = var.labels
  environment          = var.environment
  replicas             = var.orchestrator_replicas
  resources            = var.orchestrator_resources
  
  image_registry       = var.image_registry
  image_tag            = var.image_tag != "" ? var.image_tag : "latest"
  image_pull_policy    = var.image_pull_policy
  
  service_account_name = kubernetes_service_account.orchestrator.metadata[0].name
  redis_secret_name    = module.storage.redis_secret_name
  config_map_name      = kubernetes_config_map.shared_config.metadata[0].name
  
  storage_class        = var.storage_class
  storage_size         = "50Gi"
  
  nfs_enabled          = var.nfs_enabled
  nfs_pvc_name         = var.nfs_enabled ? kubernetes_persistent_volume_claim.nfs[0].metadata[0].name : ""
  
  node_selector = var.node_selector
  tolerations   = var.tolerations
}

# Storage Module (Redis, ClickHouse, etc.)
module "storage" {
  source = "./k3s-modules/storage"

  prefix      = var.prefix
  namespace   = kubernetes_namespace.storage.metadata[0].name
  labels      = var.labels
  
  storage_class = var.storage_class
  
  # Redis configuration
  redis_enabled      = var.redis_enabled
  redis_replicas     = var.redis_replicas
  redis_storage_size = var.redis_storage_size
  redis_resources    = var.redis_resources
  
  # ClickHouse configuration
  clickhouse_enabled      = var.clickhouse_enabled
  clickhouse_replicas     = var.clickhouse_replicas
  clickhouse_storage_size = var.clickhouse_storage_size
  clickhouse_resources    = var.clickhouse_resources
  clickhouse_database_name = "e2b"
}

# NFS Provisioner for shared storage
resource "kubernetes_persistent_volume_claim" "nfs" {
  count = var.nfs_enabled ? 1 : 0

  metadata {
    name      = "${var.prefix}nfs-shared"
    namespace = kubernetes_namespace.main.metadata[0].name
    labels    = var.labels
  }

  spec {
    access_modes = ["ReadWriteMany"]
    storage_class_name = "nfs"

    resources {
      requests = {
        storage = var.nfs_storage_size
      }
    }
  }
}

# Monitoring Stack
resource "helm_release" "prometheus" {
  count = var.monitoring_enabled ? 1 : 0

  name       = "prometheus"
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  namespace  = kubernetes_namespace.monitoring.metadata[0].name
  version    = "51.3.0"

  values = [
    yamlencode({
      prometheus = {
        prometheusSpec = {
          retention = "30d"
          storageSpec = {
            volumeClaimTemplate = {
              spec = {
                storageClassName = var.storage_class
                resources = {
                  requests = {
                    storage = "50Gi"
                  }
                }
              }
            }
          }
        }
      }
      grafana = {
        enabled = true
        adminPassword = random_password.grafana_password[0].result
        persistence = {
          enabled = true
          storageClassName = var.storage_class
          size = "10Gi"
        }
      }
      alertmanager = {
        alertmanagerSpec = {
          storage = {
            volumeClaimTemplate = {
              spec = {
                storageClassName = var.storage_class
                resources = {
                  requests = {
                    storage = "10Gi"
                  }
                }
              }
            }
          }
        }
      }
    })
  ]
}

resource "random_password" "grafana_password" {
  count   = var.monitoring_enabled ? 1 : 0
  length  = 16
  special = true
}

# Loki for log aggregation
resource "helm_release" "loki" {
  count = var.loki_enabled ? 1 : 0

  name       = "loki"
  repository = "https://grafana.github.io/helm-charts"
  chart      = "loki-stack"
  namespace  = kubernetes_namespace.monitoring.metadata[0].name
  version    = "2.9.11"

  values = [
    yamlencode({
      loki = {
        persistence = {
          enabled = true
          storageClassName = var.storage_class
          size = var.loki_storage_size
        }
      }
      promtail = {
        enabled = true
      }
    })
  ]
}

# Ingress Controller (Traefik for K3s)
resource "helm_release" "traefik" {
  count = var.ingress_enabled ? 1 : 0

  name       = "traefik"
  repository = "https://helm.traefik.io/traefik"
  chart      = "traefik"
  namespace  = "kube-system"
  version    = "24.0.0"

  values = [
    yamlencode({
      deployment = {
        replicas = 2
      }
      service = {
        type = "LoadBalancer"
      }
      ingressClass = {
        enabled = true
        isDefaultClass = true
      }
      providers = {
        kubernetesIngress = {
          publishedService = {
            enabled = true
          }
        }
      }
    })
  ]
}

# Cert-manager for TLS certificates
resource "helm_release" "cert_manager" {
  count = var.tls_enabled ? 1 : 0

  name       = "cert-manager"
  repository = "https://charts.jetstack.io"
  chart      = "cert-manager"
  namespace  = "cert-manager"
  version    = "v1.13.1"

  create_namespace = true

  set {
    name  = "installCRDs"
    value = "true"
  }
}

resource "kubernetes_manifest" "letsencrypt_issuer" {
  count = var.tls_enabled ? 1 : 0

  manifest = {
    apiVersion = "cert-manager.io/v1"
    kind       = "ClusterIssuer"
    metadata = {
      name = "letsencrypt-prod"
    }
    spec = {
      acme = {
        server = "https://acme-v02.api.letsencrypt.org/directory"
        email  = "admin@${var.domain}"
        privateKeySecretRef = {
          name = "letsencrypt-prod"
        }
        solvers = [
          {
            http01 = {
              ingress = {
                class = var.ingress_class
              }
            }
          }
        ]
      }
    }
  }

  depends_on = [helm_release.cert_manager]
}