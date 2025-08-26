terraform {
  required_version = ">= 1.5.0, < 1.6.0"
  backend "local" {
    path = "terraform.tfstate"
  }
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.23.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.11.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5.1"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.2.0"
    }
  }
}

# K3s cluster configuration
provider "kubernetes" {
  config_path    = var.kubeconfig_path
  config_context = var.kubeconfig_context
}

provider "helm" {
  kubernetes {
    config_path    = var.kubeconfig_path
    config_context = var.kubeconfig_context
  }
}

# Namespaces
resource "kubernetes_namespace" "main" {
  metadata {
    name = var.namespace
    labels = merge(
      var.labels,
      {
        "environment" = var.environment
      }
    )
  }
}

resource "kubernetes_namespace" "storage" {
  metadata {
    name = "${var.namespace}-storage"
    labels = merge(
      var.labels,
      {
        "environment" = var.environment
        "component"   = "storage"
      }
    )
  }
}

resource "kubernetes_namespace" "monitoring" {
  metadata {
    name = "${var.namespace}-monitoring"
    labels = merge(
      var.labels,
      {
        "environment" = var.environment
        "component"   = "monitoring"
      }
    )
  }
}

# Storage Class for persistent volumes
resource "kubernetes_storage_class" "local_path" {
  metadata {
    name = "local-path"
    annotations = {
      "storageclass.kubernetes.io/is-default-class" = "true"
    }
  }
  storage_provisioner    = "rancher.io/local-path"
  reclaim_policy         = "Delete"
  volume_binding_mode    = "WaitForFirstConsumer"
  allow_volume_expansion = true
}

# ConfigMap for shared configuration
resource "kubernetes_config_map" "shared_config" {
  metadata {
    name      = "shared-config"
    namespace = kubernetes_namespace.main.metadata[0].name
  }

  data = {
    environment     = var.environment
    cluster_name    = var.cluster_name
    region          = var.region
    consul_enabled  = "false"
    nomad_enabled   = "false"
    kubernetes_mode = "true"
  }
}

# Secret for sensitive configuration
resource "kubernetes_secret" "shared_secrets" {
  metadata {
    name      = "shared-secrets"
    namespace = kubernetes_namespace.main.metadata[0].name
  }

  type = "Opaque"

  data = {
    # These will be populated by actual secret values
    api_token = base64encode(random_password.api_token.result)
    db_password = base64encode(random_password.db_password.result)
  }
}

# Random passwords for services
resource "random_password" "api_token" {
  length  = 32
  special = true
}

resource "random_password" "db_password" {
  length  = 32
  special = true
}

# Service accounts for different components
resource "kubernetes_service_account" "api" {
  metadata {
    name      = "api-service-account"
    namespace = kubernetes_namespace.main.metadata[0].name
    labels    = var.labels
  }
}

resource "kubernetes_service_account" "orchestrator" {
  metadata {
    name      = "orchestrator-service-account"
    namespace = kubernetes_namespace.main.metadata[0].name
    labels    = var.labels
  }
}

resource "kubernetes_service_account" "build" {
  metadata {
    name      = "build-service-account"
    namespace = kubernetes_namespace.main.metadata[0].name
    labels    = var.labels
  }
}

# RBAC for service accounts
resource "kubernetes_cluster_role" "orchestrator" {
  metadata {
    name = "orchestrator-role"
  }

  rule {
    api_groups = [""]
    resources  = ["pods", "services", "configmaps", "secrets", "persistentvolumeclaims"]
    verbs      = ["get", "list", "watch", "create", "update", "patch", "delete"]
  }

  rule {
    api_groups = ["apps"]
    resources  = ["deployments", "statefulsets", "daemonsets", "replicasets"]
    verbs      = ["get", "list", "watch", "create", "update", "patch", "delete"]
  }

  rule {
    api_groups = ["batch"]
    resources  = ["jobs", "cronjobs"]
    verbs      = ["get", "list", "watch", "create", "update", "patch", "delete"]
  }
}

resource "kubernetes_cluster_role_binding" "orchestrator" {
  metadata {
    name = "orchestrator-role-binding"
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = kubernetes_cluster_role.orchestrator.metadata[0].name
  }

  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account.orchestrator.metadata[0].name
    namespace = kubernetes_namespace.main.metadata[0].name
  }
}

# Network policies for security
resource "kubernetes_network_policy" "default_deny_ingress" {
  metadata {
    name      = "default-deny-ingress"
    namespace = kubernetes_namespace.main.metadata[0].name
  }

  spec {
    pod_selector {}
    policy_types = ["Ingress"]
  }
}

resource "kubernetes_network_policy" "allow_internal" {
  metadata {
    name      = "allow-internal"
    namespace = kubernetes_namespace.main.metadata[0].name
  }

  spec {
    pod_selector {}

    ingress {
      from {
        namespace_selector {
          match_labels = {
            name = kubernetes_namespace.main.metadata[0].name
          }
        }
      }
    }

    policy_types = ["Ingress"]
  }
}

# Priority classes for pod scheduling
resource "kubernetes_priority_class" "high" {
  metadata {
    name = "high-priority"
  }
  value = 1000
  global_default = false
  description = "High priority class for critical services"
}

resource "kubernetes_priority_class" "medium" {
  metadata {
    name = "medium-priority"
  }
  value = 100
  global_default = true
  description = "Medium priority class for standard services"
}

resource "kubernetes_priority_class" "low" {
  metadata {
    name = "low-priority"
  }
  value = 10
  global_default = false
  description = "Low priority class for non-critical services"
}