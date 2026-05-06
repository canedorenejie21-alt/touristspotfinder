#!/bin/bash
# Tourism Guide PH - APK Builder with Custom Icon & Email Validation

set -e

echo "=========================================="
echo "Tourism Guide PH - Final APK Builder"
echo "=========================================="
echo ""

cd /home/suwang/Philippine_tourism_guide_system/frontend_flutter

# Step 1: Clean
echo "1️⃣ Cleaning previous build..."
flutter clean

# Step 2: Dependencies
echo "2️⃣ Getting dependencies..."
flutter pub get

# Step 3: Build
echo "3️⃣ Building APK with custom icon and email validation..."
echo "   This takes 10-20 minutes. Check progress: tail -f /tmp/apk-build-final.log"
echo ""
flutter build apk --release 2>&1 | tee /tmp/apk-build-final.log

# Step 4: Result
if [ -f "build/app/outputs/flutter-apk/app-release.apk" ]; then
  echo ""
  echo "✅✅✅ SUCCESS! ✅✅✅"
  echo ""
  echo "📦 APK Location:"
  echo "$(pwd)/build/app/outputs/flutter-apk/app-release.apk"
  echo ""
  ls -lh build/app/outputs/flutter-apk/app-release.apk
  echo ""
  echo "📲 INSTALL ON PHONE:"
  echo "  1. Copy APK to phone (USB/email/cloud)"
  echo "  2. Tap to install"
  echo "  3. Allow 'Unknown sources' if prompted"
  echo ""
  echo "🔧 REQUIRED: Backend must be running!"
  echo "   On computer: cd backend_fastapi"
  echo "   source .venv/bin/activate"
  echo "   uvicorn app.main:app --host 0.0.0.0 --port 8000"
  echo ""
  echo "🌐 Phone browser test: http://192.168.101.14:8000/api/health"
  echo "   Should show: {\"status\":\"ok\"}"
else
  echo ""
  echo "❌ Build failed. Check errors:"
  tail -50 /tmp/apk-build-final.log | grep -i "error\|fail" -A 2 -B 2 || tail -30 /tmp/apk-build-final.log
  exit 1
fi
