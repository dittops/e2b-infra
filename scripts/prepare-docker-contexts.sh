#!/bin/bash
set -e

# Script to copy shared dependencies to each package folder for Docker builds

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PACKAGES_DIR="$ROOT_DIR/packages"

echo "Preparing Docker build contexts..."

# List of packages that need dependencies
PACKAGES=(
    "api"
    "orchestrator"
    "client-proxy"
    "docker-reverse-proxy"
    "envd"
    "db"
    "clickhouse"
)

# Copy shared folder to all packages that need it
for package in "${PACKAGES[@]}"; do
    if [[ -d "$PACKAGES_DIR/$package" ]]; then
        echo "Preparing $package..."
        
        # Copy shared folder as .shared
        if [[ -d "$PACKAGES_DIR/shared" ]]; then
            echo "  Copying shared -> $package/.shared"
            rm -rf "$PACKAGES_DIR/$package/.shared"
            cp -r "$PACKAGES_DIR/shared" "$PACKAGES_DIR/$package/.shared"
        fi
        
        # Special dependencies for specific packages
        case $package in
            api)
                # API needs db and clickhouse packages
                if [[ -d "$PACKAGES_DIR/db" ]]; then
                    echo "  Copying db -> $package/.db"
                    rm -rf "$PACKAGES_DIR/$package/.db"
                    cp -r "$PACKAGES_DIR/db" "$PACKAGES_DIR/$package/.db"
                fi
                if [[ -d "$PACKAGES_DIR/clickhouse" ]]; then
                    echo "  Copying clickhouse -> $package/.clickhouse"
                    rm -rf "$PACKAGES_DIR/$package/.clickhouse"
                    cp -r "$PACKAGES_DIR/clickhouse" "$PACKAGES_DIR/$package/.clickhouse"
                fi
                ;;
            orchestrator)
                # Orchestrator might need db
                if [[ -d "$PACKAGES_DIR/db" ]]; then
                    echo "  Copying db -> $package/.db"
                    rm -rf "$PACKAGES_DIR/$package/.db"
                    cp -r "$PACKAGES_DIR/db" "$PACKAGES_DIR/$package/.db"
                fi
                ;;
        esac
    fi
done

echo "✓ Build contexts prepared"
echo ""
echo "Hidden dependency folders created:"
find "$PACKAGES_DIR" -type d -name ".*" -maxdepth 2 | grep -E "\.(shared|db|clickhouse)$" | sort

# Add .gitignore entries for these folders
for package in "${PACKAGES[@]}"; do
    GITIGNORE="$PACKAGES_DIR/$package/.gitignore"
    if [[ -d "$PACKAGES_DIR/$package" ]]; then
        # Check if .gitignore exists, if not create it
        if [[ ! -f "$GITIGNORE" ]]; then
            echo "# Docker build dependencies" > "$GITIGNORE"
        fi
        
        # Add entries if they don't exist
        if ! grep -q "^\.shared" "$GITIGNORE" 2>/dev/null; then
            echo ".shared/" >> "$GITIGNORE"
        fi
        if ! grep -q "^\.db" "$GITIGNORE" 2>/dev/null; then
            echo ".db/" >> "$GITIGNORE"
        fi
        if ! grep -q "^\.clickhouse" "$GITIGNORE" 2>/dev/null; then
            echo ".clickhouse/" >> "$GITIGNORE"
        fi
    fi
done

echo ""
echo "✓ .gitignore files updated"