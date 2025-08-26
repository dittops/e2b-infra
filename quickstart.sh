#!/bin/bash
set -e

# E2B Infrastructure K3s Quick Start Script
# This script automates the complete deployment process

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
DEPLOYMENT_TYPE="${1:-local}"  # local, docker-compose, or k3s
SKIP_BUILD="${SKIP_BUILD:-false}"
REGISTRY="${REGISTRY:-localhost:5000}"
TAG="${TAG:-latest}"

print_banner() {
    echo -e "${GREEN}"
    echo "============================================"
    echo "   E2B Infrastructure Quick Start"
    echo "============================================"
    echo -e "${NC}"
}

print_usage() {
    cat << EOF
Usage: $0 [DEPLOYMENT_TYPE]

DEPLOYMENT_TYPE:
  local          - Full K3s deployment with local registry (default)
  docker-compose - Docker Compose development environment
  k3s           - Deploy to existing K3s cluster

Environment Variables:
  SKIP_BUILD    - Skip building Docker images (default: false)
  REGISTRY      - Docker registry (default: localhost:5000)
  TAG          - Image tag (default: latest)

Examples:
  # Local K3s deployment
  $0 local

  # Docker Compose development
  $0 docker-compose

  # Deploy to existing K3s
  SKIP_BUILD=true $0 k3s

EOF
}

check_requirements() {
    echo -e "${YELLOW}Checking requirements...${NC}"
    
    # Check for Docker
    if ! command -v docker &> /dev/null; then
        echo -e "${RED}✗ Docker is not installed${NC}"
        echo "Please install Docker: https://docs.docker.com/get-docker/"
        exit 1
    fi
    echo -e "${GREEN}✓ Docker is installed${NC}"
    
    # Check for git
    if ! command -v git &> /dev/null; then
        echo -e "${RED}✗ Git is not installed${NC}"
        exit 1
    fi
    echo -e "${GREEN}✓ Git is installed${NC}"
    
    # Check for required tools based on deployment type
    if [[ "$DEPLOYMENT_TYPE" == "local" ]] || [[ "$DEPLOYMENT_TYPE" == "k3s" ]]; then
        if ! command -v kubectl &> /dev/null && [[ "$DEPLOYMENT_TYPE" == "k3s" ]]; then
            echo -e "${RED}✗ kubectl is not installed${NC}"
            echo "Please install kubectl: https://kubernetes.io/docs/tasks/tools/"
            exit 1
        fi
        
        if ! command -v terraform &> /dev/null; then
            echo -e "${YELLOW}⚠ Terraform is not installed${NC}"
            echo "Installing Terraform..."
            install_terraform
        fi
    fi
    
    echo -e "${GREEN}✓ All requirements met${NC}\n"
}

install_terraform() {
    # Install Terraform if not present
    TERRAFORM_VERSION="1.5.7"
    wget -q https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip
    unzip -q terraform_${TERRAFORM_VERSION}_linux_amd64.zip
    sudo mv terraform /usr/local/bin/
    rm terraform_${TERRAFORM_VERSION}_linux_amd64.zip
    echo -e "${GREEN}✓ Terraform installed${NC}"
}

setup_local_registry() {
    echo -e "${YELLOW}Setting up local Docker registry...${NC}"
    
    if docker ps | grep -q "registry:2"; then
        echo -e "${GREEN}✓ Registry already running${NC}"
    else
        docker run -d \
            -p 5000:5000 \
            --restart=always \
            --name registry \
            registry:2
        echo -e "${GREEN}✓ Local registry started at localhost:5000${NC}"
    fi
}

build_docker_images() {
    if [[ "$SKIP_BUILD" == "true" ]]; then
        echo -e "${YELLOW}Skipping Docker image build (SKIP_BUILD=true)${NC}"
        return
    fi
    
    echo -e "${YELLOW}Preparing Docker build contexts...${NC}"
    chmod +x scripts/prepare-docker-contexts.sh
    ./scripts/prepare-docker-contexts.sh
    
    echo -e "${YELLOW}Building Docker images...${NC}"
    chmod +x scripts/build-docker-images.sh
    
    ./scripts/build-docker-images.sh \
        --registry "$REGISTRY" \
        --tag "$TAG" \
        --parallel
    
    echo -e "${GREEN}✓ Docker images built${NC}"
}

deploy_docker_compose() {
    echo -e "${YELLOW}Deploying with Docker Compose...${NC}"
    
    # Start services
    docker-compose up -d
    
    # Wait for services to be ready
    echo -e "${YELLOW}Waiting for services to be ready...${NC}"
    sleep 10
    
    # Check service health
    echo -e "${YELLOW}Checking service health...${NC}"
    docker-compose ps
    
    echo -e "${GREEN}✓ Docker Compose deployment complete${NC}"
    echo -e "${BLUE}Services available at:${NC}"
    echo "  • API: http://localhost:3000"
    echo "  • Orchestrator: localhost:5000"
    echo "  • Redis: localhost:6379"
    echo "  • PostgreSQL: localhost:5432"
    echo "  • ClickHouse: http://localhost:8123"
    echo ""
    echo -e "${YELLOW}View logs: docker-compose logs -f${NC}"
}

install_k3s() {
    echo -e "${YELLOW}Installing K3s...${NC}"
    
    if command -v k3s &> /dev/null; then
        echo -e "${GREEN}✓ K3s already installed${NC}"
    else
        chmod +x scripts/setup-k3s.sh
        sudo ./scripts/setup-k3s.sh server
        
        # Configure kubectl for current user
        mkdir -p ~/.kube
        sudo cp /etc/rancher/k3s/k3s.yaml ~/.kube/config
        sudo chown $(id -u):$(id -g) ~/.kube/config
        
        echo -e "${GREEN}✓ K3s installed${NC}"
    fi
    
    # Wait for K3s to be ready
    echo -e "${YELLOW}Waiting for K3s to be ready...${NC}"
    kubectl wait --for=condition=Ready nodes --all --timeout=300s
}

deploy_to_k3s() {
    echo -e "${YELLOW}Deploying to K3s...${NC}"
    
    # Generate tfvars if not exists
    if [ ! -f k3s.tfvars ]; then
        echo -e "${YELLOW}Generating k3s.tfvars from example...${NC}"
        cp k3s.tfvars.example k3s.tfvars
        
        # Update registry in tfvars
        sed -i "s|image_registry = .*|image_registry = \"$REGISTRY\"|" k3s.tfvars
    fi
    
    # Initialize Terraform
    echo -e "${YELLOW}Initializing Terraform...${NC}"
    terraform init
    
    # Apply Terraform configuration
    echo -e "${YELLOW}Applying Terraform configuration...${NC}"
    terraform apply -var-file=k3s.tfvars -auto-approve
    
    echo -e "${GREEN}✓ K3s deployment complete${NC}"
    
    # Show deployment status
    echo -e "${BLUE}Deployment Status:${NC}"
    kubectl get nodes
    echo ""
    kubectl get pods -n e2b-infra
    echo ""
    kubectl get svc -n e2b-infra
}

setup_monitoring() {
    echo -e "${YELLOW}Setting up monitoring (optional)...${NC}"
    
    if [[ "$DEPLOYMENT_TYPE" == "docker-compose" ]]; then
        docker-compose --profile monitoring up -d
        echo -e "${GREEN}✓ Monitoring stack started${NC}"
        echo "  • Grafana: http://localhost:3030 (admin/admin)"
        echo "  • Prometheus: http://localhost:9091"
    elif [[ "$DEPLOYMENT_TYPE" == "k3s" ]] || [[ "$DEPLOYMENT_TYPE" == "local" ]]; then
        # Monitoring is deployed via Terraform if enabled
        if kubectl get ns e2b-infra-monitoring &> /dev/null; then
            echo -e "${GREEN}✓ Monitoring namespace exists${NC}"
            kubectl get pods -n e2b-infra-monitoring
        fi
    fi
}

cleanup() {
    echo -e "${YELLOW}Cleaning up on error...${NC}"
    if [[ "$DEPLOYMENT_TYPE" == "docker-compose" ]]; then
        docker-compose down
    fi
}

main() {
    print_banner
    
    # Parse arguments
    if [[ "$1" == "-h" ]] || [[ "$1" == "--help" ]]; then
        print_usage
        exit 0
    fi
    
    # Trap errors
    trap cleanup ERR
    
    # Check requirements
    check_requirements
    
    echo -e "${BLUE}Deployment Type: $DEPLOYMENT_TYPE${NC}"
    echo -e "${BLUE}Registry: $REGISTRY${NC}"
    echo -e "${BLUE}Tag: $TAG${NC}"
    echo ""
    
    case "$DEPLOYMENT_TYPE" in
        docker-compose)
            build_docker_images
            deploy_docker_compose
            setup_monitoring
            ;;
            
        k3s)
            setup_local_registry
            build_docker_images
            deploy_to_k3s
            setup_monitoring
            ;;
            
        local)
            install_k3s
            setup_local_registry
            build_docker_images
            deploy_to_k3s
            setup_monitoring
            ;;
            
        *)
            echo -e "${RED}Invalid deployment type: $DEPLOYMENT_TYPE${NC}"
            print_usage
            exit 1
            ;;
    esac
    
    echo ""
    echo -e "${GREEN}============================================${NC}"
    echo -e "${GREEN}   Deployment Complete!${NC}"
    echo -e "${GREEN}============================================${NC}"
    echo ""
    
    # Print next steps
    echo -e "${BLUE}Next Steps:${NC}"
    case "$DEPLOYMENT_TYPE" in
        docker-compose)
            echo "1. Check service logs: docker-compose logs -f"
            echo "2. Access API: curl http://localhost:3000/health"
            echo "3. Stop services: docker-compose down"
            ;;
            
        k3s|local)
            echo "1. Check pod status: kubectl get pods -n e2b-infra"
            echo "2. View logs: kubectl logs -n e2b-infra -f deployment/e2b-api"
            echo "3. Port forward services: kubectl port-forward -n e2b-infra svc/e2b-api 3000:3000"
            echo "4. Access Grafana: kubectl port-forward -n e2b-infra-monitoring svc/prometheus-grafana 3030:80"
            ;;
    esac
    echo ""
    echo -e "${YELLOW}For more information, see K3S_DEPLOYMENT.md${NC}"
}

# Run the main function
main "$@"