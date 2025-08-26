#!/bin/bash
# Startup script for Azure server VMs running Consul and Nomad in server mode

set -e

# Send the log output from this script to user-data.log, syslog, and the console
exec > >(tee /var/log/user-data.log | logger -t user-data -s 2>/dev/console) 2>&1

# Set system limits
ulimit -n 65536
export GOMAXPROCS='nproc'

# Azure Instance Metadata Service
IMDS_URL="http://169.254.169.254/metadata/instance"
IMDS_HEADER="Metadata:true"

# Get instance metadata
INSTANCE_NAME=$(curl -H "$IMDS_HEADER" -s "$IMDS_URL/compute/name?api-version=2021-02-01&format=text")
RESOURCE_GROUP=$(curl -H "$IMDS_HEADER" -s "$IMDS_URL/compute/resourceGroupName?api-version=2021-02-01&format=text")
SUBSCRIPTION_ID=$(curl -H "$IMDS_HEADER" -s "$IMDS_URL/compute/subscriptionId?api-version=2021-02-01&format=text")
PRIVATE_IP=$(curl -H "$IMDS_HEADER" -s "$IMDS_URL/network/interface/0/ipv4/ipAddress/0/privateIpAddress?api-version=2021-02-01&format=text")

echo "Instance Name: $INSTANCE_NAME"
echo "Resource Group: $RESOURCE_GROUP"
echo "Private IP: $PRIVATE_IP"

# Install Azure CLI if not present
if ! command -v az &> /dev/null; then
    curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash
fi

# Login with managed identity
az login --identity

# Get secrets from Key Vault
CONSUL_TOKEN=$(az keyvault secret show --vault-name "${KEY_VAULT_NAME}" --name "${CONSUL_TOKEN_SECRET_ID##*/}" --query value -o tsv)
NOMAD_TOKEN=$(az keyvault secret show --vault-name "${KEY_VAULT_NAME}" --name "${NOMAD_TOKEN_SECRET_ID##*/}" --query value -o tsv)
CONSUL_GOSSIP_ENCRYPTION_KEY=$(az keyvault secret show --vault-name "${KEY_VAULT_NAME}" --name "${CONSUL_GOSSIP_KEY_SECRET_ID##*/}" --query value -o tsv)

# Download startup scripts from storage
az storage blob download \
    --account-name "${STORAGE_ACCOUNT_NAME}" \
    --container-name "setup" \
    --name "scripts/run-consul-azure.sh" \
    --file "/opt/consul/bin/run-consul.sh" \
    --auth-mode login

az storage blob download \
    --account-name "${STORAGE_ACCOUNT_NAME}" \
    --container-name "setup" \
    --name "scripts/run-nomad-azure.sh" \
    --file "/opt/nomad/bin/run-nomad.sh" \
    --auth-mode login

chmod +x /opt/consul/bin/run-consul.sh /opt/nomad/bin/run-nomad.sh

# Start Consul in server mode
/opt/consul/bin/run-consul.sh \
    --server \
    --cluster-tag-name "${CLUSTER_TAG_NAME}" \
    --consul-token "$CONSUL_TOKEN" \
    --enable-gossip-encryption \
    --gossip-encryption-key "$CONSUL_GOSSIP_ENCRYPTION_KEY" \
    --azure-resource-group "$RESOURCE_GROUP" \
    --azure-subscription "$SUBSCRIPTION_ID"

# Start Nomad in server mode
/opt/nomad/bin/run-nomad.sh \
    --server \
    --num-servers "${NUM_SERVERS}" \
    --consul-token "$CONSUL_TOKEN" \
    --nomad-token "$NOMAD_TOKEN" \
    --azure-resource-group "$RESOURCE_GROUP" \
    --azure-subscription "$SUBSCRIPTION_ID"

echo "Server initialization complete"