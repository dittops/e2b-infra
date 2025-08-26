#!/bin/bash
set -e

# Simple test script to verify Docker builds work

echo "Testing Docker build setup..."

# Test 1: Check if Docker is running
echo -n "1. Docker daemon: "
if docker info > /dev/null 2>&1; then
    echo "✓ Running"
else
    echo "✗ Not running"
    exit 1
fi

# Test 2: Start local registry if needed
echo -n "2. Local registry: "
if docker ps | grep -q registry:2; then
    echo "✓ Already running"
else
    echo "Starting..."
    docker run -d -p 5000:5000 --restart=always --name registry registry:2
    echo "✓ Started"
fi

# Test 3: Test building a simple service (DB migrations)
echo "3. Testing db service build..."
cd "$(dirname "$0")"

# Create temporary build context
BUILD_DIR=".build/test-db"
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

# Copy necessary files
cp -r packages/db/* "$BUILD_DIR/"
if [ -d packages/shared ]; then
    cp -r packages/shared "$BUILD_DIR/.shared"
fi

echo "   Build context prepared in $BUILD_DIR"

# Try to build
echo "   Building db image..."
if docker build -t localhost:5000/e2b/db:test -f "$BUILD_DIR/Dockerfile" "$BUILD_DIR"; then
    echo "   ✓ DB service built successfully"
else
    echo "   ✗ DB service build failed"
    exit 1
fi

# Clean up
rm -rf "$BUILD_DIR"

echo ""
echo "✓ Docker build setup is working!"
echo ""
echo "Next steps:"
echo "1. Build all images: ./scripts/build-docker-images.sh"
echo "2. Start services: docker-compose up -d"
echo "3. Or use quick start: ./quickstart.sh docker-compose"