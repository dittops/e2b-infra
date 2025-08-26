#!/bin/bash
# Script to configure and run Nomad on Azure VMs

set -e

readonly NOMAD_CONFIG_FILE="/opt/nomad/config/nomad.hcl"
readonly NOMAD_SERVICE_FILE="/etc/systemd/system/nomad.service"
readonly AZURE_IMDS_URL="http://169.254.169.254/metadata/instance"

# Parse command-line arguments
while [[ $# -gt 0 ]]; do
  case "$1" in
    --server)
      SERVER_MODE="true"
      shift
      ;;
    --client)
      CLIENT_MODE="true"
      shift
      ;;
    --num-servers)
      NUM_SERVERS="$2"
      shift 2
      ;;
    --consul-token)
      CONSUL_TOKEN="$2"
      shift 2
      ;;
    --nomad-token)
      NOMAD_TOKEN="$2"
      shift 2
      ;;
    --azure-resource-group)
      RESOURCE_GROUP="$2"
      shift 2
      ;;
    --azure-subscription)
      SUBSCRIPTION_ID="$2"
      shift 2
      ;;
    *)
      echo "Unknown argument: $1"
      exit 1
      ;;
  esac
done

# Get instance metadata
INSTANCE_NAME=$(curl -H "Metadata:true" -s "$AZURE_IMDS_URL/compute/name?api-version=2021-02-01&format=text")
PRIVATE_IP=$(curl -H "Metadata:true" -s "$AZURE_IMDS_URL/network/interface/0/ipv4/ipAddress/0/privateIpAddress?api-version=2021-02-01&format=text")
REGION=$(curl -H "Metadata:true" -s "$AZURE_IMDS_URL/compute/location?api-version=2021-02-01&format=text")

# Create Nomad configuration
cat > "$NOMAD_CONFIG_FILE" <<EOF
datacenter = "azure-dc1"
region     = "$REGION"
name       = "$INSTANCE_NAME"
data_dir   = "/opt/nomad/data"
log_level  = "INFO"

bind_addr = "0.0.0.0"

advertise {
  http = "$PRIVATE_IP"
  rpc  = "$PRIVATE_IP"
  serf = "$PRIVATE_IP"
}

EOF

# Server configuration
if [[ "$SERVER_MODE" == "true" ]]; then
  cat >> "$NOMAD_CONFIG_FILE" <<EOF
server {
  enabled          = true
  bootstrap_expect = ${NUM_SERVERS:-3}
  
  server_join {
    retry_join = ["provider=azure tag_name=cluster-tag tag_value=server subscription_id=$SUBSCRIPTION_ID resource_group=$RESOURCE_GROUP"]
    retry_max = 10
    retry_interval = "30s"
  }
}

acl {
  enabled = true
}
EOF
fi

# Client configuration
if [[ "$CLIENT_MODE" == "true" ]]; then
  cat >> "$NOMAD_CONFIG_FILE" <<EOF
client {
  enabled = true
  
  server_join {
    retry_join = ["provider=azure tag_name=cluster-tag tag_value=server subscription_id=$SUBSCRIPTION_ID resource_group=$RESOURCE_GROUP"]
    retry_max = 10
    retry_interval = "30s"
  }
  
  host_volume "docker-sock-ro" {
    path      = "/var/run/docker.sock"
    read_only = true
  }
  
  meta {
    "node_type" = "azure"
    "region"    = "$REGION"
  }
  
  options {
    "driver.raw_exec.enable" = "1"
    "docker.privileged.enabled" = "true"
  }
}

plugin "docker" {
  config {
    allow_privileged = true
    volumes {
      enabled = true
    }
  }
}

plugin "raw_exec" {
  config {
    enabled = true
  }
}
EOF
fi

# Consul integration
cat >> "$NOMAD_CONFIG_FILE" <<EOF
consul {
  address = "127.0.0.1:8500"
  token   = "$CONSUL_TOKEN"
  
  server_service_name = "nomad"
  client_service_name = "nomad-client"
  
  auto_advertise = true
  server_auto_join = true
  client_auto_join = true
}

telemetry {
  collection_interval = "1s"
  disable_hostname = true
  prometheus_metrics = true
  publish_allocation_metrics = true
  publish_node_metrics = true
}

autopilot {
  cleanup_dead_servers      = true
  last_contact_threshold    = "200ms"
  max_trailing_logs         = 250
  server_stabilization_time = "10s"
  enable_redundancy_zones   = false
  disable_upgrade_migration = false
  enable_custom_upgrades    = false
}
EOF

# Create systemd service
cat > "$NOMAD_SERVICE_FILE" <<EOF
[Unit]
Description=Nomad
Documentation=https://nomadproject.io/docs/
Wants=network-online.target
After=network-online.target consul.service
ConditionFileNotEmpty=$NOMAD_CONFIG_FILE

[Service]
Type=notify
User=root
Group=root
ExecStart=/opt/nomad/bin/nomad agent -config=$NOMAD_CONFIG_FILE
ExecReload=/bin/kill -HUP \$MAINPID
KillMode=process
Restart=on-failure
RestartSec=2
StartLimitBurst=3
LimitNOFILE=65536
TasksMax=infinity
OOMScoreAdjust=-1000

[Install]
WantedBy=multi-user.target
EOF

# Reload systemd and start Nomad
systemctl daemon-reload
systemctl enable nomad
systemctl restart nomad

echo "Nomad is now running on $INSTANCE_NAME"