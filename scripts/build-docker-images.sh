#!/bin/bash
set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PACKAGES_DIR="$ROOT_DIR/packages"

# Default values
REGISTRY="${DOCKER_REGISTRY:-localhost:5000}"
TAG="${IMAGE_TAG:-latest}"
BUILD_ALL="${BUILD_ALL:-true}"
PUSH_IMAGES="${PUSH_IMAGES:-false}"
USE_CACHE="${USE_CACHE:-true}"
PARALLEL_BUILDS="${PARALLEL_BUILDS:-false}"

# List of services to build
declare -a SERVICES=(
    "api"
    "orchestrator"
    "clickhouse"
    "client-proxy"
    "docker-reverse-proxy"
    "envd"
    "db"
)

# Function to print colored output
print_color() {
    local color=$1
    shift
    echo -e "${color}$@${NC}"
}

# Function to print usage
usage() {
    cat << EOF
Usage: $0 [OPTIONS] [SERVICE...]

Build Docker images for E2B infrastructure services.

OPTIONS:
    -r, --registry REGISTRY    Docker registry (default: localhost:5000)
    -t, --tag TAG             Image tag (default: latest)
    -p, --push                Push images to registry after building
    -P, --parallel            Build images in parallel
    -n, --no-cache            Build without cache
    -h, --help                Show this help message

SERVICES:
    api                       API service
    orchestrator             Orchestrator service  
    clickhouse               ClickHouse database
    client-proxy             Client proxy service
    docker-reverse-proxy     Docker reverse proxy
    envd                     Environment daemon
    db                       Database migrations
    all                      Build all services (default)

EXAMPLES:
    # Build all images with default settings
    $0

    # Build specific services
    $0 api orchestrator

    # Build and push to custom registry
    $0 --registry myregistry.io --push --tag v1.0.0

    # Build in parallel without cache
    $0 --parallel --no-cache

EOF
}

# Parse command line arguments
SERVICES_TO_BUILD=()
while [[ $# -gt 0 ]]; do
    case $1 in
        -r|--registry)
            REGISTRY="$2"
            shift 2
            ;;
        -t|--tag)
            TAG="$2"
            shift 2
            ;;
        -p|--push)
            PUSH_IMAGES="true"
            shift
            ;;
        -P|--parallel)
            PARALLEL_BUILDS="true"
            shift
            ;;
        -n|--no-cache)
            USE_CACHE="false"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        all)
            BUILD_ALL="true"
            shift
            ;;
        *)
            if [[ " ${SERVICES[@]} " =~ " $1 " ]]; then
                SERVICES_TO_BUILD+=("$1")
                BUILD_ALL="false"
            else
                print_color "$RED" "Unknown option or service: $1"
                usage
                exit 1
            fi
            shift
            ;;
    esac
done

# If no specific services selected, build all
if [[ "$BUILD_ALL" == "true" ]] || [[ ${#SERVICES_TO_BUILD[@]} -eq 0 ]]; then
    SERVICES_TO_BUILD=("${SERVICES[@]}")
fi

# Function to check if Docker is installed and running
check_docker() {
    if ! command -v docker &> /dev/null; then
        print_color "$RED" "Docker is not installed. Please install Docker first."
        exit 1
    fi

    if ! docker info &> /dev/null; then
        print_color "$RED" "Docker is not running. Please start Docker daemon."
        exit 1
    fi

    print_color "$GREEN" "✓ Docker is installed and running"
}

# Function to setup local registry if needed
setup_local_registry() {
    if [[ "$REGISTRY" == "localhost:5000" ]]; then
        if ! docker ps | grep -q registry:2; then
            print_color "$YELLOW" "Starting local Docker registry..."
            docker run -d -p 5000:5000 --restart=always --name registry registry:2 || true
            print_color "$GREEN" "✓ Local registry started at localhost:5000"
        else
            print_color "$GREEN" "✓ Local registry is already running"
        fi
    fi
}

# Function to prepare build context
prepare_build_context() {
    local service=$1
    local build_dir="$ROOT_DIR/.build/$service"
    
    print_color "$BLUE" "Preparing build context for $service..."
    
    # Create build directory
    rm -rf "$build_dir"
    mkdir -p "$build_dir"
    
    # Copy service-specific files
    cp -r "$PACKAGES_DIR/$service"/* "$build_dir/"
    
    # Copy common dependencies based on service needs
    if [[ "$service" != "db" ]] && [[ "$service" != "shared" ]]; then
        if [[ -d "$PACKAGES_DIR/shared" ]]; then
            cp -r "$PACKAGES_DIR/shared" "$build_dir/.shared"
        fi
    fi
    
    # Copy db package for services that need it (like API)
    if [[ "$service" == "api" ]] || [[ "$service" == "orchestrator" ]]; then
        if [[ -d "$PACKAGES_DIR/db" ]]; then
            cp -r "$PACKAGES_DIR/db" "$build_dir/.db"
        fi
        if [[ -d "$PACKAGES_DIR/clickhouse" ]]; then
            cp -r "$PACKAGES_DIR/clickhouse" "$build_dir/.clickhouse"
        fi
    fi
    
    # For db service, copy shared package
    if [[ "$service" == "db" ]]; then
        if [[ -d "$PACKAGES_DIR/shared" ]]; then
            cp -r "$PACKAGES_DIR/shared" "$build_dir/.shared"
        fi
    fi
    
    # For envd service, ensure we have the needed structure
    if [[ "$service" == "envd" ]]; then
        if [[ -d "$PACKAGES_DIR/shared" ]]; then
            cp -r "$PACKAGES_DIR/shared" "$build_dir/.shared"
        fi
        # Copy envd to .envd for the build context
        cp -r "$PACKAGES_DIR/envd" "$build_dir/.envd"
    fi
    
    echo "$build_dir"
}

# Function to build a single service
build_service() {
    local service=$1
    local dockerfile="Dockerfile"
    local image_name="$REGISTRY/e2b/$service:$TAG"
    
    print_color "$YELLOW" "Building $service..."
    
    # Check if service directory exists
    if [[ ! -d "$PACKAGES_DIR/$service" ]]; then
        print_color "$RED" "Service directory not found: $PACKAGES_DIR/$service"
        return 1
    fi
    
    # Check if Dockerfile exists
    if [[ ! -f "$PACKAGES_DIR/$service/$dockerfile" ]]; then
        print_color "$RED" "Dockerfile not found for $service"
        return 1
    fi
    
    # Prepare build context
    local build_context=$(prepare_build_context "$service")
    
    # Build arguments
    local build_args=(
        "--tag" "$image_name"
        "--file" "$build_context/$dockerfile"
    )
    
    if [[ "$USE_CACHE" == "false" ]]; then
        build_args+=("--no-cache")
    fi
    
    # Add build-time arguments
    build_args+=(
        "--build-arg" "VERSION=$TAG"
        "--build-arg" "BUILD_DATE=$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
        "--build-arg" "VCS_REF=$(git rev-parse --short HEAD 2>/dev/null || echo 'unknown')"
    )
    
    # Build the image
    if docker build "${build_args[@]}" "$build_context"; then
        print_color "$GREEN" "✓ Successfully built $service"
        
        # Push if requested
        if [[ "$PUSH_IMAGES" == "true" ]]; then
            push_image "$image_name"
        fi
        
        # Cleanup build context
        rm -rf "$build_context"
        return 0
    else
        print_color "$RED" "✗ Failed to build $service"
        rm -rf "$build_context"
        return 1
    fi
}

# Function to build envd with multiple Dockerfiles
build_envd() {
    local service="envd"
    local success=true
    
    # Check which Dockerfiles exist
    local dockerfiles=()
    if [[ -f "$PACKAGES_DIR/$service/Dockerfile" ]]; then
        dockerfiles+=("Dockerfile")
    fi
    if [[ -f "$PACKAGES_DIR/$service/debug.Dockerfile" ]]; then
        dockerfiles+=("debug.Dockerfile")
    fi
    if [[ -f "$PACKAGES_DIR/$service/generate.Dockerfile" ]]; then
        dockerfiles+=("generate.Dockerfile")
    fi
    
    if [[ ${#dockerfiles[@]} -eq 0 ]]; then
        print_color "$YELLOW" "No Dockerfiles found for envd, creating default..."
        # Use the main Dockerfile if it exists now
        dockerfiles=("Dockerfile")
    fi
    
    for dockerfile in "${dockerfiles[@]}"; do
        local suffix=""
        if [[ "$dockerfile" != "Dockerfile" ]]; then
            suffix="-${dockerfile%.Dockerfile}"
        fi
        
        local image_name="$REGISTRY/e2b/$service$suffix:$TAG"
        
        print_color "$YELLOW" "Building $service$suffix..."
        
        # Prepare build context
        local build_context=$(prepare_build_context "$service")
        
        # Build the image
        if docker build \
            --tag "$image_name" \
            --file "$build_context/$dockerfile" \
            $([ "$USE_CACHE" == "false" ] && echo "--no-cache") \
            "$build_context"; then
            print_color "$GREEN" "✓ Successfully built $service$suffix"
            
            if [[ "$PUSH_IMAGES" == "true" ]]; then
                push_image "$image_name"
            fi
        else
            print_color "$RED" "✗ Failed to build $service$suffix"
            success=false
        fi
        
        rm -rf "$build_context"
    done
    
    [[ "$success" == "true" ]] && return 0 || return 1
}

# Function to push image to registry
push_image() {
    local image=$1
    print_color "$YELLOW" "Pushing $image..."
    
    if docker push "$image"; then
        print_color "$GREEN" "✓ Successfully pushed $image"
        return 0
    else
        print_color "$RED" "✗ Failed to push $image"
        return 1
    fi
}

# Function to build all services
build_all() {
    local failed_services=()
    local successful_services=()
    
    if [[ "$PARALLEL_BUILDS" == "true" ]]; then
        print_color "$YELLOW" "Building services in parallel..."
        
        for service in "${SERVICES_TO_BUILD[@]}"; do
            if [[ "$service" == "envd" ]]; then
                build_envd &
            else
                build_service "$service" &
            fi
        done
        
        wait
    else
        print_color "$YELLOW" "Building services sequentially..."
        
        for service in "${SERVICES_TO_BUILD[@]}"; do
            if [[ "$service" == "envd" ]]; then
                if build_envd; then
                    successful_services+=("$service")
                else
                    failed_services+=("$service")
                fi
            else
                if build_service "$service"; then
                    successful_services+=("$service")
                else
                    failed_services+=("$service")
                fi
            fi
        done
    fi
    
    # Print summary
    echo
    print_color "$BLUE" "========================================="
    print_color "$BLUE" "Build Summary"
    print_color "$BLUE" "========================================="
    
    if [[ ${#successful_services[@]} -gt 0 ]]; then
        print_color "$GREEN" "Successfully built:"
        for service in "${successful_services[@]}"; do
            echo "  ✓ $service"
        done
    fi
    
    if [[ ${#failed_services[@]} -gt 0 ]]; then
        print_color "$RED" "Failed to build:"
        for service in "${failed_services[@]}"; do
            echo "  ✗ $service"
        done
        return 1
    fi
    
    return 0
}

# Function to list built images
list_images() {
    print_color "$BLUE" "========================================="
    print_color "$BLUE" "Built Images"
    print_color "$BLUE" "========================================="
    
    docker images | grep -E "^$REGISTRY/e2b" || true
}

# Main execution
main() {
    print_color "$GREEN" "========================================="
    print_color "$GREEN" "E2B Docker Image Builder"
    print_color "$GREEN" "========================================="
    
    # Print configuration
    print_color "$BLUE" "Configuration:"
    echo "  Registry: $REGISTRY"
    echo "  Tag: $TAG"
    echo "  Push: $PUSH_IMAGES"
    echo "  Parallel: $PARALLEL_BUILDS"
    echo "  Use Cache: $USE_CACHE"
    echo "  Services: ${SERVICES_TO_BUILD[*]}"
    echo
    
    # Check prerequisites
    check_docker
    
    # Setup local registry if needed
    setup_local_registry
    
    # Build services
    if build_all; then
        print_color "$GREEN" "✓ Build completed successfully!"
        list_images
        
        if [[ "$REGISTRY" == "localhost:5000" ]]; then
            echo
            print_color "$YELLOW" "To use these images in K3s, update your k3s.tfvars:"
            echo "  image_registry = \"$REGISTRY\""
        fi
    else
        print_color "$RED" "✗ Build failed!"
        exit 1
    fi
}

# Run main function
main