#!/bin/bash
set -e

echo "Testing Docker Compose build setup..."
echo ""

# 1. Prepare contexts
echo "1. Preparing build contexts..."
./scripts/prepare-docker-contexts.sh
echo "   ✓ Contexts prepared"
echo ""

# 2. Test building a single service
echo "2. Testing single service build (db)..."
docker-compose build --no-cache db-migrate
echo "   ✓ DB service built successfully"
echo ""

# 3. List built images
echo "3. Built images:"
docker images | grep -E "localhost:5000/e2b|REPOSITORY" || echo "No images built yet"
echo ""

echo "✓ Docker Compose build setup is working!"
echo ""
echo "To build all services: docker-compose build"
echo "To start services: docker-compose up -d"