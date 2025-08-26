#!/bin/bash
set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}E2B Infrastructure K3s Setup Script${NC}"
echo -e "${GREEN}========================================${NC}"

# Check if running as root
if [ "$EUID" -ne 0 ]; then 
   echo -e "${RED}Please run as root (use sudo)${NC}"
   exit 1
fi

# Parse command line arguments
K3S_VERSION="${K3S_VERSION:-latest}"
CLUSTER_NAME="${CLUSTER_NAME:-e2b-k3s}"
NODE_TYPE="${1:-server}"  # server or agent
SERVER_URL="${2:-}"       # Required for agent nodes

# Function to install K3s server
install_k3s_server() {
    echo -e "${YELLOW}Installing K3s server node...${NC}"
    
    # Install K3s with specific configurations
    curl -sfL https://get.k3s.io | sh -s - server \
        --cluster-init \
        --disable traefik \
        --disable servicelb \
        --write-kubeconfig-mode 644 \
        --node-name "${CLUSTER_NAME}-server" \
        --cluster-cidr "10.42.0.0/16" \
        --service-cidr "10.43.0.0/16" \
        --cluster-dns "10.43.0.10" \
        --disable-cloud-controller \
        --kube-apiserver-arg "enable-admission-plugins=PodSecurityPolicy" \
        --kubelet-arg "max-pods=250" \
        --kube-controller-manager-arg "node-cidr-mask-size=24"
    
    # Wait for K3s to be ready
    echo -e "${YELLOW}Waiting for K3s to be ready...${NC}"
    kubectl wait --for=condition=Ready nodes --all --timeout=300s
    
    # Get the node token for adding worker nodes
    echo -e "${GREEN}K3s server installed successfully!${NC}"
    echo -e "${YELLOW}Node token (save this for adding worker nodes):${NC}"
    cat /var/lib/rancher/k3s/server/node-token
    echo ""
    echo -e "${YELLOW}Server URL for worker nodes: https://$(hostname -I | awk '{print $1}'):6443${NC}"
}

# Function to install K3s agent (worker node)
install_k3s_agent() {
    if [ -z "$SERVER_URL" ]; then
        echo -e "${RED}SERVER_URL is required for agent installation${NC}"
        echo "Usage: $0 agent <SERVER_URL>"
        exit 1
    fi
    
    echo -e "${YELLOW}Installing K3s agent node...${NC}"
    echo -e "${YELLOW}Server URL: $SERVER_URL${NC}"
    
    # Prompt for node token
    read -p "Enter the node token from the server: " NODE_TOKEN
    
    # Install K3s agent
    curl -sfL https://get.k3s.io | K3S_URL="$SERVER_URL" K3S_TOKEN="$NODE_TOKEN" sh -s - agent \
        --node-name "${CLUSTER_NAME}-worker-$(hostname)" \
        --kubelet-arg "max-pods=250"
    
    echo -e "${GREEN}K3s agent installed successfully!${NC}"
}

# Function to install required components
install_components() {
    echo -e "${YELLOW}Installing required components...${NC}"
    
    # Install local-path-provisioner for storage
    kubectl apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/v0.0.24/deploy/local-path-storage.yaml
    
    # Set local-path as default storage class
    kubectl patch storageclass local-path -p '{"metadata": {"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'
    
    # Install metrics-server for HPA
    kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
    
    # Patch metrics-server for K3s
    kubectl patch deployment metrics-server -n kube-system --type='json' \
        -p='[{"op": "add", "path": "/spec/template/spec/containers/0/args/-", "value": "--kubelet-insecure-tls"}]'
    
    echo -e "${GREEN}Components installed successfully!${NC}"
}

# Function to configure kubectl for non-root users
configure_kubectl() {
    echo -e "${YELLOW}Configuring kubectl for non-root access...${NC}"
    
    # Create .kube directory for the current sudo user
    if [ -n "$SUDO_USER" ]; then
        USER_HOME=$(eval echo ~$SUDO_USER)
        mkdir -p "$USER_HOME/.kube"
        cp /etc/rancher/k3s/k3s.yaml "$USER_HOME/.kube/config"
        chown -R "$SUDO_USER:$SUDO_USER" "$USER_HOME/.kube"
        
        echo -e "${GREEN}kubectl configured for user: $SUDO_USER${NC}"
        echo -e "${YELLOW}You can now use kubectl without sudo${NC}"
    fi
}

# Function to install Helm
install_helm() {
    echo -e "${YELLOW}Installing Helm...${NC}"
    
    curl -fsSL -o get_helm.sh https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3
    chmod 700 get_helm.sh
    ./get_helm.sh
    rm get_helm.sh
    
    echo -e "${GREEN}Helm installed successfully!${NC}"
}

# Function to setup NFS provisioner
setup_nfs() {
    echo -e "${YELLOW}Setting up NFS provisioner...${NC}"
    
    # Add NFS provisioner helm repo
    helm repo add nfs-subdir-external-provisioner https://kubernetes-sigs.github.io/nfs-subdir-external-provisioner/
    helm repo update
    
    # Install NFS provisioner
    helm install nfs-subdir-external-provisioner nfs-subdir-external-provisioner/nfs-subdir-external-provisioner \
        --set nfs.server=localhost \
        --set nfs.path=/srv/nfs/kubedata \
        --create-namespace \
        --namespace nfs-provisioner
    
    # Create NFS storage class
    cat <<EOF | kubectl apply -f -
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: nfs
provisioner: cluster.local/nfs-subdir-external-provisioner
parameters:
  archiveOnDelete: "false"
allowVolumeExpansion: true
reclaimPolicy: Delete
EOF
    
    echo -e "${GREEN}NFS provisioner installed!${NC}"
}

# Function to display cluster info
show_cluster_info() {
    echo -e "${GREEN}========================================${NC}"
    echo -e "${GREEN}K3s Cluster Information${NC}"
    echo -e "${GREEN}========================================${NC}"
    
    echo -e "${YELLOW}Nodes:${NC}"
    kubectl get nodes -o wide
    
    echo -e "\n${YELLOW}System Pods:${NC}"
    kubectl get pods -n kube-system
    
    echo -e "\n${YELLOW}Storage Classes:${NC}"
    kubectl get storageclass
    
    echo -e "\n${YELLOW}Cluster Info:${NC}"
    kubectl cluster-info
}

# Main installation flow
case "$NODE_TYPE" in
    server)
        echo -e "${GREEN}Setting up K3s server node...${NC}"
        install_k3s_server
        install_components
        install_helm
        configure_kubectl
        show_cluster_info
        
        echo -e "\n${GREEN}========================================${NC}"
        echo -e "${GREEN}K3s server setup complete!${NC}"
        echo -e "${GREEN}========================================${NC}"
        echo -e "${YELLOW}Next steps:${NC}"
        echo -e "1. Save the node token shown above"
        echo -e "2. Use the token to add worker nodes"
        echo -e "3. Deploy the infrastructure using Terraform:"
        echo -e "   cd /datadisk/ajmal/e2b-infra"
        echo -e "   terraform init"
        echo -e "   terraform plan -var-file=k3s.tfvars"
        echo -e "   terraform apply -var-file=k3s.tfvars"
        ;;
        
    agent)
        echo -e "${GREEN}Setting up K3s agent node...${NC}"
        install_k3s_agent
        echo -e "\n${GREEN}K3s agent setup complete!${NC}"
        ;;
        
    *)
        echo -e "${RED}Invalid node type. Use 'server' or 'agent'${NC}"
        echo "Usage: $0 [server|agent] [SERVER_URL]"
        exit 1
        ;;
esac