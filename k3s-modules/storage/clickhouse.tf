resource "kubernetes_stateful_set" "clickhouse" {
  count = var.clickhouse_enabled ? 1 : 0

  metadata {
    name      = "${var.prefix}clickhouse"
    namespace = var.namespace
    labels = merge(
      var.labels,
      {
        "app"       = "clickhouse"
        "component" = "database"
      }
    )
  }

  spec {
    replicas = var.clickhouse_replicas
    service_name = "${var.prefix}clickhouse"

    selector {
      match_labels = {
        "app" = "clickhouse"
      }
    }

    template {
      metadata {
        labels = {
          "app"       = "clickhouse"
          "component" = "database"
        }
      }

      spec {
        container {
          name  = "clickhouse"
          image = "clickhouse/clickhouse-server:23.8-alpine"

          port {
            name           = "native"
            container_port = 9000
            protocol       = "TCP"
          }

          port {
            name           = "http"
            container_port = 8123
            protocol       = "TCP"
          }

          port {
            name           = "interserver"
            container_port = 9009
            protocol       = "TCP"
          }

          env {
            name  = "CLICKHOUSE_DB"
            value = var.clickhouse_database_name
          }

          env {
            name  = "CLICKHOUSE_USER"
            value = "default"
          }

          env {
            name = "CLICKHOUSE_PASSWORD"
            value_from {
              secret_key_ref {
                name = kubernetes_secret.clickhouse_credentials[0].metadata[0].name
                key  = "password"
              }
            }
          }

          resources {
            requests = {
              memory = var.clickhouse_resources.requests.memory
              cpu    = var.clickhouse_resources.requests.cpu
            }
            limits = {
              memory = var.clickhouse_resources.limits.memory
              cpu    = var.clickhouse_resources.limits.cpu
            }
          }

          liveness_probe {
            http_get {
              path = "/ping"
              port = "http"
            }
            initial_delay_seconds = 30
            period_seconds        = 10
          }

          readiness_probe {
            http_get {
              path = "/ping"
              port = "http"
            }
            initial_delay_seconds = 5
            period_seconds        = 5
          }

          volume_mount {
            name       = "data"
            mount_path = "/var/lib/clickhouse"
          }

          volume_mount {
            name       = "config"
            mount_path = "/etc/clickhouse-server/config.d"
          }

          volume_mount {
            name       = "users"
            mount_path = "/etc/clickhouse-server/users.d"
          }
        }

        volume {
          name = "config"
          config_map {
            name = kubernetes_config_map.clickhouse_config[0].metadata[0].name
          }
        }

        volume {
          name = "users"
          config_map {
            name = kubernetes_config_map.clickhouse_users[0].metadata[0].name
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
            "app" = "clickhouse"
          }
        )
      }

      spec {
        access_modes = ["ReadWriteOnce"]
        storage_class_name = var.storage_class

        resources {
          requests = {
            storage = var.clickhouse_storage_size
          }
        }
      }
    }
  }
}

resource "kubernetes_service" "clickhouse" {
  count = var.clickhouse_enabled ? 1 : 0

  metadata {
    name      = "${var.prefix}clickhouse"
    namespace = var.namespace
    labels = merge(
      var.labels,
      {
        "app"       = "clickhouse"
        "component" = "database"
      }
    )
  }

  spec {
    type = "ClusterIP"

    selector = {
      "app" = "clickhouse"
    }

    port {
      name        = "native"
      port        = 9000
      target_port = "native"
      protocol    = "TCP"
    }

    port {
      name        = "http"
      port        = 8123
      target_port = "http"
      protocol    = "TCP"
    }
  }
}

resource "kubernetes_config_map" "clickhouse_config" {
  count = var.clickhouse_enabled ? 1 : 0

  metadata {
    name      = "${var.prefix}clickhouse-config"
    namespace = var.namespace
    labels    = var.labels
  }

  data = {
    "custom_settings.xml" = <<-EOF
      <?xml version="1.0"?>
      <yandex>
        <logger>
          <level>information</level>
          <console>true</console>
        </logger>
        
        <listen_host>::</listen_host>
        
        <http_port>8123</http_port>
        <tcp_port>9000</tcp_port>
        <interserver_http_port>9009</interserver_http_port>
        
        <max_connections>4096</max_connections>
        <keep_alive_timeout>3</keep_alive_timeout>
        <max_concurrent_queries>100</max_concurrent_queries>
        
        <uncompressed_cache_size>8589934592</uncompressed_cache_size>
        <mark_cache_size>5368709120</mark_cache_size>
        
        <path>/var/lib/clickhouse/</path>
        <tmp_path>/var/lib/clickhouse/tmp/</tmp_path>
        <user_files_path>/var/lib/clickhouse/user_files/</user_files_path>
        <access_control_path>/var/lib/clickhouse/access/</access_control_path>
        
        <mlock_executable>false</mlock_executable>
        
        <remote_servers>
          <cluster>
            <shard>
              <replica>
                <host>clickhouse-0</host>
                <port>9000</port>
              </replica>
            </shard>
          </cluster>
        </remote_servers>
        
        <zookeeper incl="zookeeper" optional="true" />
        
        <macros>
          <cluster>cluster</cluster>
          <shard>1</shard>
          <replica>1</replica>
        </macros>
        
        <distributed_ddl>
          <path>/clickhouse/task_queue/ddl</path>
        </distributed_ddl>
        
        <format_schema_path>/var/lib/clickhouse/format_schemas/</format_schema_path>
      </yandex>
    EOF
  }
}

resource "kubernetes_config_map" "clickhouse_users" {
  count = var.clickhouse_enabled ? 1 : 0

  metadata {
    name      = "${var.prefix}clickhouse-users"
    namespace = var.namespace
    labels    = var.labels
  }

  data = {
    "users.xml" = <<-EOF
      <?xml version="1.0"?>
      <yandex>
        <users>
          <default>
            <password from_env="CLICKHOUSE_PASSWORD" />
            <networks>
              <ip>::/0</ip>
            </networks>
            <profile>default</profile>
            <quota>default</quota>
          </default>
        </users>
        
        <profiles>
          <default>
            <max_memory_usage>10000000000</max_memory_usage>
            <use_uncompressed_cache>0</use_uncompressed_cache>
            <load_balancing>random</load_balancing>
          </default>
        </profiles>
        
        <quotas>
          <default>
            <interval>
              <duration>3600</duration>
              <queries>0</queries>
              <errors>0</errors>
              <result_rows>0</result_rows>
              <read_rows>0</read_rows>
              <execution_time>0</execution_time>
            </interval>
          </default>
        </quotas>
      </yandex>
    EOF
  }
}

resource "random_password" "clickhouse_password" {
  count   = var.clickhouse_enabled ? 1 : 0
  length  = 32
  special = true
}

resource "kubernetes_secret" "clickhouse_credentials" {
  count = var.clickhouse_enabled ? 1 : 0

  metadata {
    name      = "${var.prefix}clickhouse-credentials"
    namespace = var.namespace
    labels    = var.labels
  }

  type = "Opaque"

  data = {
    password = base64encode(random_password.clickhouse_password[0].result)
    url      = base64encode("clickhouse://default:${random_password.clickhouse_password[0].result}@${kubernetes_service.clickhouse[0].metadata[0].name}:9000/${var.clickhouse_database_name}")
    host     = base64encode(kubernetes_service.clickhouse[0].metadata[0].name)
    port     = base64encode("9000")
    database = base64encode(var.clickhouse_database_name)
    user     = base64encode("default")
  }
}

resource "kubernetes_job" "clickhouse_migrate" {
  count = var.clickhouse_enabled ? 1 : 0

  metadata {
    name      = "${var.prefix}clickhouse-migrate"
    namespace = var.namespace
    labels    = var.labels
  }

  spec {
    template {
      metadata {
        labels = {
          "app" = "clickhouse-migrate"
        }
      }

      spec {
        restart_policy = "OnFailure"

        container {
          name  = "migrate"
          image = "migrate/migrate:latest"

          command = [
            "migrate",
            "-path", "/migrations",
            "-database", "clickhouse://${kubernetes_service.clickhouse[0].metadata[0].name}:9000?database=${var.clickhouse_database_name}",
            "up"
          ]

          volume_mount {
            name       = "migrations"
            mount_path = "/migrations"
          }
        }

        volume {
          name = "migrations"
          config_map {
            name = kubernetes_config_map.clickhouse_migrations[0].metadata[0].name
          }
        }
      }
    }
  }

  depends_on = [
    kubernetes_stateful_set.clickhouse,
    kubernetes_service.clickhouse
  ]
}

resource "kubernetes_config_map" "clickhouse_migrations" {
  count = var.clickhouse_enabled ? 1 : 0

  metadata {
    name      = "${var.prefix}clickhouse-migrations"
    namespace = var.namespace
    labels    = var.labels
  }

  data = {
    "001_init.up.sql" = <<-EOF
      CREATE DATABASE IF NOT EXISTS ${var.clickhouse_database_name};
      
      CREATE TABLE IF NOT EXISTS ${var.clickhouse_database_name}.metrics (
        timestamp DateTime,
        metric_name String,
        value Float64,
        tags Nested(
          key String,
          value String
        )
      ) ENGINE = MergeTree()
      ORDER BY (metric_name, timestamp)
      PARTITION BY toYYYYMM(timestamp);
      
      CREATE TABLE IF NOT EXISTS ${var.clickhouse_database_name}.logs (
        timestamp DateTime,
        level String,
        message String,
        service String,
        trace_id String,
        span_id String,
        attributes String
      ) ENGINE = MergeTree()
      ORDER BY (service, timestamp)
      PARTITION BY toYYYYMM(timestamp);
    EOF
  }
}