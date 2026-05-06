#!/bin/bash
# Check APK build status

APK_DIR="/home/suwang/Philippine_tourism_guide_system/frontend_flutter/build/app/outputs/flutter-apk"
APK_FILE="$APK_DIR/app-release.apk"
LOG_FILE="/tmp/apk-build.log"

echo "=========================================="
echo "📱 APK Build Status"
echo "=========================================="
echo ""

# Check if build process is running
if pgrep -f "flutter.*build" >/dev/null 2>&1; then
  echo "⏳ BUILD IN PROGRESS..."
  echo ""
  echo "📊 Recent progress:"
  tail -10 "$LOG_FILE" 2>/dev/null || echo "Waiting for output..."
  echo ""
  echo "🔍 Monitor live: tail -f $LOG_FILE"
  echo ""
  echo "⏱️  Estimated time remaining: 5-15 minutes"
else
  echo "✅ Build process completed"
  echo ""
  
  if [ -f "$APK_FILE" ]; then
    echo "📦 APK IS READY!"
    echo "   File: $APK_FILE"
    ls -lh "$APK_FILE"
    echo ""
    echo "📲 INSTALLATION:"
    echo "   Method 1 (USB): cp $APK_FILE /sdcard/Downloads/"
    echo "   Method 2 (ADB):  adb install $APK_FILE"
    echo "   Method 3: Email/cloud transfer"
    echo ""
    echo "🔧 BEFORE INSTALLING:"
    echo "   Make sure backend is running:"
    echo "   cd backend_fastapi && source .venv/bin/activate && uvicorn app.main:app --host 0.0.0.0 --port 8000"
  else
    echo "⚠️  Build finished but APK not found"
    echo "   Check for errors: tail -50 $LOG_FILE"
  fi
fi

echo ""
echo "═══════════════════════════════════════════"
echo "Quick commands:"
echo "  Check status:      ./apk-status.sh"
echo "  View full log:     tail -f $LOG_FILE"
echo "  Kill build:        pkill -f flutter"
echo "  Check APK dir:     ls -la $APK_DIR/"
