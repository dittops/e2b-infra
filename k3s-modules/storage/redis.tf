resource "kubernetes_stateful_set" "redis" {
  count = var.redis_enabled ? 1 : 0

  metadata {
    name      = "${var.prefix}redis"
    namespace = var.namespace
    labels = merge(
      var.labels,
      {
        "app"       = "redis"
        "component" = "cache"
      }
    )
  }

  spec {
    replicas = var.redis_replicas
    service_name = "${var.prefix}redis"

    selector {
      match_labels = {
        "app" = "redis"
      }
    }

    template {
      metadata {
        labels = {
          "app"       = "redis"
          "component" = "cache"
        }
      }

      spec {
        container {
          name  = "redis"
          image = "redis:7-alpine"
          
          command = [
            "redis-server",
            "/etc/redis/redis.conf"
          ]

          port {
            name           = "redis"
            container_port = 6379
            protocol       = "TCP"
          }

          resources {
            requests = {
              memory = var.redis_resources.requests.memory
              cpu    = var.redis_resources.requests.cpu
            }
            limits = {
              memory = var.redis_resources.limits.memory
              cpu    = var.redis_resources.limits.cpu
            }
          }

          liveness_probe {
            exec {
              command = ["redis-cli", "ping"]
            }
            initial_delay_seconds = 30
            period_seconds        = 10
          }

          readiness_probe {
            exec {
              command = ["redis-cli", "ping"]
            }
            initial_delay_seconds = 5
            period_seconds        = 5
          }

          volume_mount {
            name       = "data"
            mount_path = "/data"
          }

          volume_mount {
            name       = "config"
            mount_path = "/etc/redis"
          }
        }

        volume {
          name = "config"
          config_map {
            name = kubernetes_config_map.redis_config[0].metadata[0].name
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
            "app" = "redis"
          }
        )
      }

      spec {
        access_modes = ["ReadWriteOnce"]
        storage_class_name = var.storage_class

        resources {
          requests = {
            storage = var.redis_storage_size
          }
        }
      }
    }
  }
}

resource "kubernetes_service" "redis" {
  count = var.redis_enabled ? 1 : 0

  metadata {
    name      = "${var.prefix}redis"
    namespace = var.namespace
    labels = merge(
      var.labels,
      {
        "app"       = "redis"
        "component" = "cache"
      }
    )
  }

  spec {
    type = "ClusterIP"

    selector = {
      "app" = "redis"
    }

    port {
      name        = "redis"
      port        = 6379
      target_port = "redis"
      protocol    = "TCP"
    }
  }
}

resource "kubernetes_config_map" "redis_config" {
  count = var.redis_enabled ? 1 : 0

  metadata {
    name      = "${var.prefix}redis-config"
    namespace = var.namespace
    labels    = var.labels
  }

  data = {
    "redis.conf" = <<-EOF
      # Redis configuration
      bind 0.0.0.0
      protected-mode yes
      port 6379
      tcp-backlog 511
      timeout 0
      tcp-keepalive 300
      
      # Persistence
      dir /data
      dbfilename dump.rdb
      save 900 1
      save 300 10
      save 60 10000
      stop-writes-on-bgsave-error yes
      rdbcompression yes
      rdbchecksum yes
      
      # Logging
      loglevel notice
      logfile ""
      
      # Memory management
      maxmemory 0
      maxmemory-policy allkeys-lru
      
      # Append only file
      appendonly yes
      appendfilename "appendonly.aof"
      appendfsync everysec
      no-appendfsync-on-rewrite no
      auto-aof-rewrite-percentage 100
      auto-aof-rewrite-min-size 64mb
      
      # Lua scripting
      lua-time-limit 5000
      
      # Slow log
      slowlog-log-slower-than 10000
      slowlog-max-len 128
      
      # Event notification
      notify-keyspace-events ""
      
      # Advanced config
      hash-max-ziplist-entries 512
      hash-max-ziplist-value 64
      list-max-ziplist-size -2
      list-compress-depth 0
      set-max-intset-entries 512
      zset-max-ziplist-entries 128
      zset-max-ziplist-value 64
      hll-sparse-max-bytes 3000
      stream-node-max-bytes 4096
      stream-node-max-entries 100
      activerehashing yes
      client-output-buffer-limit normal 0 0 0
      client-output-buffer-limit replica 256mb 64mb 60
      client-output-buffer-limit pubsub 32mb 8mb 60
      hz 10
      dynamic-hz yes
      aof-rewrite-incremental-fsync yes
      rdb-save-incremental-fsync yes
    EOF
  }
}

resource "kubernetes_secret" "redis_credentials" {
  count = var.redis_enabled ? 1 : 0

  metadata {
    name      = "${var.prefix}redis-credentials"
    namespace = var.namespace
    labels    = var.labels
  }

  type = "Opaque"

  data = {
    url = base64encode("redis://${kubernetes_service.redis[0].metadata[0].name}:6379")
    host = base64encode(kubernetes_service.redis[0].metadata[0].name)
    port = base64encode("6379")
  }
}