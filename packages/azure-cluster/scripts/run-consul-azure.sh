#!/bin/bash
# Script to configure and run Consul on Azure VMs

set -e

readonly CONSUL_CONFIG_FILE="/opt/consul/config/consul.json"
readonly CONSUL_SERVICE_FILE="/etc/systemd/system/consul.service"
readonly AZURE_IMDS_URL="http://169.254.169.254/metadata/instance"

# Parse command-line arguments
while [[ $# -gt 0 ]]; do
  case "$1" in
    --server)
      SERVER_MODE="true"
      shift
      ;;
    --cluster-tag-name)
      CLUSTER_TAG_NAME="$2"
      shift 2
      ;;
    --consul-token)
      CONSUL_TOKEN="$2"
      shift 2
      ;;
    --enable-gossip-encryption)
      ENABLE_GOSSIP_ENCRYPTION="true"
      shift
      ;;
    --gossip-encryption-key)
      GOSSIP_ENCRYPTION_KEY="$2"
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
VMSS_NAME=$(curl -H "Metadata:true" -s "$AZURE_IMDS_URL/compute/vmScaleSetName?api-version=2021-02-01&format=text")

# Discover other Consul servers via Azure tags
if [[ "$SERVER_MODE" == "true" ]]; then
  echo "Discovering other Consul servers in resource group: $RESOURCE_GROUP"
  
  # Get all VMs with the cluster tag
  RETRY_JOIN_AZURE=$(cat <<EOF
{
  "provider": "azure",
  "tag_name": "cluster-tag",
  "tag_value": "$CLUSTER_TAG_NAME",
  "subscription_id": "$SUBSCRIPTION_ID",
  "resource_group": "$RESOURCE_GROUP"
}
EOF
)
  
  RETRY_JOIN_CONFIG="-retry-join 'provider=azure tag_name=cluster-tag tag_value=$CLUSTER_TAG_NAME subscription_id=$SUBSCRIPTION_ID resource_group=$RESOURCE_GROUP'"
else
  # Client mode - join any server
  RETRY_JOIN_CONFIG="-retry-join 'provider=azure tag_name=cluster-tag tag_value=$CLUSTER_TAG_NAME subscription_id=$SUBSCRIPTION_ID resource_group=$RESOURCE_GROUP'"
fi

# Create Consul configuration
cat > "$CONSUL_CONFIG_FILE" <<EOF
{
  "datacenter": "azure-dc1",
  "node_name": "$INSTANCE_NAME",
  "server": $([[ "$SERVER_MODE" == "true" ]] && echo "true" || echo "false"),
  "bootstrap_expect": ${NUM_SERVERS:-3},
  "leave_on_terminate": true,
  "skip_leave_on_interrupt": false,
  "rejoin_after_leave": true,
  "bind_addr": "$PRIVATE_IP",
  "advertise_addr": "$PRIVATE_IP",
  "client_addr": "0.0.0.0",
  "ui_config": {
    "enabled": true
  },
  "connect": {
    "enabled": true
  },
  "ports": {
    "grpc": 8502
  },
  "enable_central_service_config": true,
  "protocol": 3,
  "raft_protocol": 3,
  "recursors": ["168.63.129.16"],
  "encrypt": "$GOSSIP_ENCRYPTION_KEY",
  "acl": {
    "enabled": true,
    "default_policy": "allow",
    "enable_token_persistence": true
  },
  "performance": {
    "raft_multiplier": 1
  },
  "retry_join": ["provider=azure tag_name=cluster-tag tag_value=$CLUSTER_TAG_NAME subscription_id=$SUBSCRIPTION_ID resource_group=$RESOURCE_GROUP"]
}
EOF

# Create systemd service
cat > "$CONSUL_SERVICE_FILE" <<EOF
[Unit]
Description=Consul
Documentation=https://www.consul.io/
Requires=network-online.target
After=network-online.target
ConditionFileNotEmpty=$CONSUL_CONFIG_FILE

[Service]
Type=notify
User=consul
Group=consul
ExecStart=/opt/consul/bin/consul agent -config-dir=/opt/consul/config
ExecReload=/bin/kill -HUP \$MAINPID
KillMode=process
Restart=on-failure
LimitNOFILE=65536

[Install]
WantedBy=multi-user.target
EOF

# Reload systemd and start Consul
systemctl daemon-reload
systemctl enable consul
systemctl restart consul

echo "Consul is now running on $INSTANCE_NAME"