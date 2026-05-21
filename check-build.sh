#!/bin/bash
# Check APK build status

echo "=========================================="
echo "APK Build Status Checker"
echo "=========================================="
echo ""

# Check if build process is running
if pgrep -f "flutter.*build" >/dev/null 2>&1; then
  PID=$(pgrep -f "flutter.*build")
  echo "⏳ Build is RUNNING (PID: $PID)"
  echo ""
  echo "📊 Recent progress:"
  tail -20 /tmp/flutter-build-complete.log 2>/dev/null || echo "No log yet..."
  echo ""
  echo "🔍 Full log: tail -f /tmp/flutter-build-complete.log"
else
  echo "✅ Build process completed"
  
  # Check if APK exists
  APK="frontend_flutter/build/app/outputs/flutter-apk/app-release.apk"
  if [ -f "$APK" ]; then
    echo ""
    echo "📦 APK is READY!"
    echo "   Size: $(du -h $APK | cut -f1)"
    echo "   Path: $(pwd)/$APK"
    echo ""
    echo "📲 Next steps:"
    echo "   1. Connect phone via USB (or transfer file)"
    echo "   2. Install: adb install $APK"
    echo "   3. Or copy to phone and tap to install"
    echo ""
    IP=$(hostname -I | awk '{print $1}')
    echo "🌐 Before using:"
    echo "   Make sure backend is running on http://${IP:-YOUR_IP}:8000"
  else
    echo "⚠️  Build finished but APK not found."
    echo "   Check for errors: tail -50 /tmp/flutter-build-complete.log"
  fi
fi

echo ""
echo "═══════════════════════════════════════════"
echo "Quick commands:"
echo "  Monitor build: tail -f /tmp/flutter-build-complete.log"
echo "  Kill build:    kill $(cat /tmp/flutter-build.pid 2>/dev/null) 2>/dev/null"
echo "  Check APK:     ls -lh frontend_flutter/build/app/outputs/flutter-apk/"
