resource "kubernetes_stateful_set" "orchestrator" {
  metadata {
    name      = "${var.prefix}orchestrator"
    namespace = var.namespace
    labels = merge(
      var.labels,
      {
        "app"       = "orchestrator"
        "component" = "controller"
      }
    )
  }

  spec {
    replicas = var.replicas
    service_name = "${var.prefix}orchestrator"

    selector {
      match_labels = {
        "app" = "orchestrator"
      }
    }

    template {
      metadata {
        labels = {
          "app"       = "orchestrator"
          "component" = "controller"
        }
      }

      spec {
        service_account_name = var.service_account_name

        init_container {
          name  = "init-config"
          image = "busybox:1.36"
          
          command = ["sh", "-c", "cp /config/* /shared-config/"]
          
          volume_mount {
            name       = "config"
            mount_path = "/config"
          }
          
          volume_mount {
            name       = "shared-config"
            mount_path = "/shared-config"
          }
        }

        container {
          name  = "orchestrator"
          image = "${var.image_registry}/e2b/orchestrator:${var.image_tag}"
          image_pull_policy = var.image_pull_policy

          port {
            name           = "grpc"
            container_port = 5000
            protocol       = "TCP"
          }

          port {
            name           = "metrics"
            container_port = 9090
            protocol       = "TCP"
          }

          env {
            name  = "ENVIRONMENT"
            value = var.environment
          }

          env {
            name  = "NODE_NAME"
            value_from {
              field_ref {
                field_path = "spec.nodeName"
              }
            }
          }

          env {
            name  = "POD_NAME"
            value_from {
              field_ref {
                field_path = "metadata.name"
              }
            }
          }

          env {
            name  = "POD_NAMESPACE"
            value_from {
              field_ref {
                field_path = "metadata.namespace"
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
            grpc {
              port = 5000
            }
            initial_delay_seconds = 30
            period_seconds        = 10
          }

          readiness_probe {
            grpc {
              port = 5000
            }
            initial_delay_seconds = 5
            period_seconds        = 5
          }

          volume_mount {
            name       = "shared-config"
            mount_path = "/etc/orchestrator"
          }

          volume_mount {
            name       = "cache"
            mount_path = "/var/cache/orchestrator"
          }

          volume_mount {
            name       = "data"
            mount_path = "/var/lib/orchestrator"
          }

          dynamic "volume_mount" {
            for_each = var.nfs_enabled ? [1] : []
            content {
              name       = "nfs"
              mount_path = "/orchestrator/shared-store"
            }
          }
        }

        volume {
          name = "config"
          config_map {
            name = "orchestrator-config"
          }
        }

        volume {
          name = "shared-config"
          empty_dir {}
        }

        volume {
          name = "cache"
          empty_dir {
            size_limit = "10Gi"
          }
        }

        dynamic "volume" {
          for_each = var.nfs_enabled ? [1] : []
          content {
            name = "nfs"
            persistent_volume_claim {
              claim_name = var.nfs_pvc_name
            }
          }
        }

        node_selector = var.node_selector
        dynamic "toleration" {
          for_each = var.tolerations
          content {
            key      = toleration.value.key
            operator = toleration.value.operator
            value    = toleration.value.value
            effect   = toleration.value.effect
          }
        }
      }
    }

    volume_claim_template {
      metadata {
        name = "data"
        labels = merge(
          var.labels,
          {
            "app" = "orchestrator"
          }
        )
      }

      spec {
        access_modes = ["ReadWriteOnce"]
        storage_class_name = var.storage_class

        resources {
          requests = {
            storage = var.storage_size
          }
        }
      }
    }
  }
}

resource "kubernetes_service" "orchestrator" {
  metadata {
    name      = "${var.prefix}orchestrator"
    namespace = var.namespace
    labels = merge(
      var.labels,
      {
        "app"       = "orchestrator"
        "component" = "controller"
      }
    )
  }

  spec {
    type = "ClusterIP"
    cluster_ip = "None"  # Headless service for StatefulSet

    selector = {
      "app" = "orchestrator"
    }

    port {
      name        = "grpc"
      port        = 5000
      target_port = "grpc"
      protocol    = "TCP"
    }

    port {
      name        = "metrics"
      port        = 9090
      target_port = "metrics"
      protocol    = "TCP"
    }
  }
}

resource "kubernetes_config_map" "orchestrator_config" {
  metadata {
    name      = "orchestrator-config"
    namespace = var.namespace
    labels    = var.labels
  }

  data = {
    "config.yaml" = yamlencode({
      server = {
        grpc_port = 5000
        metrics_port = 9090
      }
      cache = {
        enabled = true
        path = "/var/cache/orchestrator"
        max_size = "10Gi"
      }
      storage = {
        path = "/var/lib/orchestrator"
      }
      shared_storage = {
        enabled = var.nfs_enabled
        path = "/orchestrator/shared-store"
      }
      network = {
        subnet = "10.244.0.0/16"
        pool_size = 1000
      }
      firecracker = {
        enabled = false  # K3s doesn't support nested virtualization by default
      }
      kubernetes = {
        enabled = true
        namespace = var.namespace
      }
    })
  }
}

resource "kubernetes_pod_disruption_budget_v1" "orchestrator" {
  metadata {
    name      = "${var.prefix}orchestrator"
    namespace = var.namespace
  }

  spec {
    min_available = 1
    
    selector {
      match_labels = {
        "app" = "orchestrator"
      }
    }
  }
}