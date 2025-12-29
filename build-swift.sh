#!/bin/bash

# Click2Minimize Build Script (Using swiftc directly)
# Alternative build script that doesn't require full Xcode

set -e

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="Click2Minimize"
APP_BUNDLE="$PROJECT_DIR/$APP_NAME.app"

echo "🔨 Building Click2Minimize..."

# Clean previous build
rm -rf "$APP_BUNDLE"

# Create app bundle structure
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

# Compile Swift source
echo "📦 Compiling Swift source..."
swiftc -O \
    -target arm64-apple-macos12.0 \
    -sdk $(xcrun --show-sdk-path) \
    -framework Cocoa \
    -framework ApplicationServices \
    -framework ServiceManagement \
    -o "$APP_BUNDLE/Contents/MacOS/$APP_NAME" \
    "$PROJECT_DIR/Click2Minimize/AppDelegate.swift"

# Copy Info.plist
cp "$PROJECT_DIR/Click2Minimize/Info.plist" "$APP_BUNDLE/Contents/"

# Create PkgInfo
echo -n "APPL????" > "$APP_BUNDLE/Contents/PkgInfo"

# Copy app icon if exists
if [ -f "$PROJECT_DIR/AppIcon.icns" ]; then
    cp "$PROJECT_DIR/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi

# Sign the app (ad-hoc signing for local use)
echo "🔐 Signing app..."
codesign --force --deep --sign - "$APP_BUNDLE" 2>/dev/null || true

echo ""
echo "✅ Build successful!"
echo "📦 App location: $APP_BUNDLE"
echo ""
echo "To install and run:"
echo "  1. Move Click2Minimize.app to /Applications/"
echo "  2. Double-click to launch"
echo "  3. Grant Accessibility permissions when prompted"
echo ""
echo "Or run directly:"
echo "  open \"$APP_BUNDLE\""
echo ""

