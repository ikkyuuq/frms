#!/bin/bash
# =============================================================================
# FMS Mobile - Environment Setup Script
# =============================================================================
# This script copies the root .env file to mobile assets before building
# Run this before: flutter run or flutter build
# =============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
MOBILE_DIR="$ROOT_DIR/apps/mobile"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo "🔄 Setting up mobile environment..."

# Check if root .env exists
if [ ! -f "$ROOT_DIR/.env" ]; then
    echo -e "${RED}❌ Error: Root .env file not found at $ROOT_DIR/.env${NC}"
    echo ""
    echo "Please create the root .env file first:"
    echo "  cp $ROOT_DIR/.env.example $ROOT_DIR/.env"
    echo "  # Edit $ROOT_DIR/.env with your actual values"
    exit 1
fi

# Copy root .env to mobile assets
echo "📋 Copying root .env to mobile assets..."
cp "$ROOT_DIR/.env" "$MOBILE_DIR/assets/.env"

echo -e "${GREEN}✅ Mobile environment set up successfully!${NC}"
echo ""
echo "You can now run:"
echo "  cd apps/mobile && flutter run"
