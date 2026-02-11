#!/bin/bash
# =============================================================================
# FMS - Simple Environment Sync Script
# =============================================================================
# This script copies the root .env file to all app directories
# Run this whenever you update the root .env file
# =============================================================================

set -e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"

echo "🔄 Syncing environment files..."
echo ""

# Check if root .env exists
if [ ! -f "$ROOT_DIR/.env" ]; then
    echo -e "${RED}❌ Error: Root .env file not found${NC}"
    echo ""
    echo "Create it first:"
    echo "  cp $ROOT_DIR/.env.example $ROOT_DIR/.env"
    echo "  # Edit $ROOT_DIR/.env with your values"
    exit 1
fi

# Copy to Server
echo "📋 Copying to Server..."
cp "$ROOT_DIR/.env" "$ROOT_DIR/apps/server/.env"
echo -e "${GREEN}✅ Server${NC}"

# Copy to Web
echo "📋 Copying to Web..."
cp "$ROOT_DIR/.env" "$ROOT_DIR/apps/web/.env"
echo -e "${GREEN}✅ Web${NC}"

# Copy to Mobile
echo "📋 Copying to Mobile..."
cp "$ROOT_DIR/.env" "$ROOT_DIR/apps/mobile/.env"
echo -e "${GREEN}✅ Mobile${NC}"

echo ""
echo -e "${GREEN}✨ All environment files synced!${NC}"
echo ""
echo "You can now run any app:"
echo "  cd apps/server && go run cmd/server/main.go"
echo "  cd apps/web && bun dev"
echo "  cd apps/mobile && flutter run"
