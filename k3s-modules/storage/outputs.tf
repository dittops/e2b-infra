output "redis_secret_name" {
  description = "Name of the Redis credentials secret"
  value       = var.redis_enabled ? kubernetes_secret.redis_credentials[0].metadata[0].name : ""
}

output "redis_service_name" {
  description = "Name of the Redis service"
  value       = var.redis_enabled ? kubernetes_service.redis[0].metadata[0].name : ""
}

output "redis_url" {
  description = "Redis connection URL"
  value       = var.redis_enabled ? "redis://${kubernetes_service.redis[0].metadata[0].name}:6379" : ""
  sensitive   = true
}

output "clickhouse_secret_name" {
  description = "Name of the ClickHouse credentials secret"
  value       = var.clickhouse_enabled ? kubernetes_secret.clickhouse_credentials[0].metadata[0].name : ""
}

output "clickhouse_service_name" {
  description = "Name of the ClickHouse service"
  value       = var.clickhouse_enabled ? kubernetes_service.clickhouse[0].metadata[0].name : ""
}

output "clickhouse_url" {
  description = "ClickHouse connection URL"
  value       = var.clickhouse_enabled ? "clickhouse://default@${kubernetes_service.clickhouse[0].metadata[0].name}:9000/${var.clickhouse_database_name}" : ""
  sensitive   = true
}