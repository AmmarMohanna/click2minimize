#!/bin/bash

# Click2Minimize Build Script
# This script builds the Click2Minimize app for macOS

set -e

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="$PROJECT_DIR/build"
APP_NAME="Click2Minimize"

echo "🔨 Building Click2Minimize..."

# Clean previous builds
rm -rf "$BUILD_DIR"

# Build the app
xcodebuild -project "$PROJECT_DIR/$APP_NAME.xcodeproj" \
    -scheme "$APP_NAME" \
    -configuration Release \
    -derivedDataPath "$BUILD_DIR" \
    -destination 'platform=macOS' \
    clean build

# Find and copy the built app
APP_PATH=$(find "$BUILD_DIR" -name "$APP_NAME.app" -type d | head -1)

if [ -n "$APP_PATH" ]; then
    cp -R "$APP_PATH" "$PROJECT_DIR/"
    echo ""
    echo "✅ Build successful!"
    echo "📦 App location: $PROJECT_DIR/$APP_NAME.app"
    echo ""
    echo "To install:"
    echo "  1. Drag Click2Minimize.app to your Applications folder"
    echo "  2. Open Click2Minimize from Applications"
    echo "  3. Grant Accessibility permissions when prompted"
    echo ""
else
    echo "❌ Build failed: Could not find the built app"
    exit 1
fi

