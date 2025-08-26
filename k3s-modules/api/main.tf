resource "kubernetes_deployment" "api" {
  metadata {
    name      = "${var.prefix}api"
    namespace = var.namespace
    labels = merge(
      var.labels,
      {
        "app"       = "api"
        "component" = "backend"
      }
    )
  }

  spec {
    replicas = var.replicas

    selector {
      match_labels = {
        "app" = "api"
      }
    }

    template {
      metadata {
        labels = {
          "app"       = "api"
          "component" = "backend"
        }
      }

      spec {
        service_account_name = var.service_account_name

        container {
          name  = "api"
          image = "${var.image_registry}/e2b/api:${var.image_tag}"
          image_pull_policy = var.image_pull_policy

          port {
            name           = "http"
            container_port = 3000
            protocol       = "TCP"
          }

          port {
            name           = "grpc"
            container_port = 3001
            protocol       = "TCP"
          }

          env {
            name  = "ENVIRONMENT"
            value = var.environment
          }

          env {
            name = "DATABASE_URL"
            value_from {
              secret_key_ref {
                name = var.database_secret_name
                key  = "url"
              }
            }
          }

          env {
            name = "REDIS_URL"
            value_from {
              secret_key_ref {
                name = var.redis_secret_name
                key  = "url"
              }
            }
          }

          env {
            name = "CLICKHOUSE_URL"
            value_from {
              secret_key_ref {
                name = var.clickhouse_secret_name
                key  = "url"
              }
            }
          }

          env_from {
            config_map_ref {
              name = var.config_map_name
            }
          }

          resources {
            requests = {
              memory = var.resources.requests.memory
              cpu    = var.resources.requests.cpu
            }
            limits = {
              memory = var.resources.limits.memory
              cpu    = var.resources.limits.cpu
            }
          }

          liveness_probe {
            http_get {
              path = "/health"
              port = "http"
            }
            initial_delay_seconds = 30
            period_seconds        = 10
          }

          readiness_probe {
            http_get {
              path = "/ready"
              port = "http"
            }
            initial_delay_seconds = 5
            period_seconds        = 5
          }

          volume_mount {
            name       = "config"
            mount_path = "/etc/api"
            read_only  = true
          }
        }

        volume {
          name = "config"
          config_map {
            name = "api-config"
          }
        }

        node_selector = var.node_selector
        toleration    = var.tolerations
      }
    }
  }
}

resource "kubernetes_service" "api" {
  metadata {
    name      = "${var.prefix}api"
    namespace = var.namespace
    labels = merge(
      var.labels,
      {
        "app"       = "api"
        "component" = "backend"
      }
    )
  }

  spec {
    type = "ClusterIP"

    selector = {
      "app" = "api"
    }

    port {
      name        = "http"
      port        = 3000
      target_port = "http"
      protocol    = "TCP"
    }

    port {
      name        = "grpc"
      port        = 3001
      target_port = "grpc"
      protocol    = "TCP"
    }
  }
}

resource "kubernetes_horizontal_pod_autoscaler_v2" "api" {
  metadata {
    name      = "${var.prefix}api"
    namespace = var.namespace
  }

  spec {
    scale_target_ref {
      api_version = "apps/v1"
      kind        = "Deployment"
      name        = kubernetes_deployment.api.metadata[0].name
    }

    min_replicas = var.min_replicas
    max_replicas = var.max_replicas

    metric {
      type = "Resource"
      resource {
        name = "cpu"
        target {
          type                = "Utilization"
          average_utilization = 70
        }
      }
    }

    metric {
      type = "Resource"
      resource {
        name = "memory"
        target {
          type                = "Utilization"
          average_utilization = 80
        }
      }
    }
  }
}

resource "kubernetes_config_map" "api_config" {
  metadata {
    name      = "api-config"
    namespace = var.namespace
    labels    = var.labels
  }

  data = {
    "config.yaml" = yamlencode({
      server = {
        port = 3000
        grpc_port = 3001
      }
      database = {
        pool_size = 10
        max_connections = 100
      }
      cache = {
        ttl = 300
      }
      features = var.features
    })
  }
}

resource "kubernetes_ingress_v1" "api" {
  count = var.ingress_enabled ? 1 : 0

  metadata {
    name      = "${var.prefix}api"
    namespace = var.namespace
    labels    = var.labels
    annotations = merge(
      {
        "kubernetes.io/ingress.class" = var.ingress_class
      },
      var.tls_enabled ? {
        "cert-manager.io/cluster-issuer" = var.cluster_issuer
      } : {}
    )
  }

  spec {
    rule {
      host = "api.${var.domain}"

      http {
        path {
          path      = "/"
          path_type = "Prefix"

          backend {
            service {
              name = kubernetes_service.api.metadata[0].name
              port {
                number = 3000
              }
            }
          }
        }
      }
    }

    dynamic "tls" {
      for_each = var.tls_enabled ? [1] : []
      content {
        hosts = ["api.${var.domain}"]
        secret_name = "${var.prefix}api-tls"
      }
    }
  }
}