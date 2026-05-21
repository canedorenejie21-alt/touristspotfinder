#!/bin/bash
# Tourism Guide PH - APK Builder with Custom Icon & Email Validation

set -e

echo "=========================================="
echo "Tourism Guide PH - Final APK Builder"
echo "=========================================="
echo ""

cd /home/suwang/Philippine_tourism_guide_system/frontend_flutter

if [ -z "$API_BASE_URL" ]; then
  IP=$(hostname -I | awk '{print $1}')
  if [ -z "$IP" ]; then
    echo "❌ Could not detect IP address."
    echo "Set API_BASE_URL to your deployed backend, for example:"
    echo "API_BASE_URL=https://your-service.onrender.com ./build-final-apk.sh"
    exit 1
  fi
  API_BASE_URL="http://${IP}:8000"
  echo "✅ Using local same-WiFi API URL"
else
  echo "✅ Using production API URL from API_BASE_URL"
fi

echo "✅ APK API URL: $API_BASE_URL"
echo "   For a published app, this must be an online HTTPS backend."
echo ""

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
flutter build apk --release --dart-define=API_BASE_URL="$API_BASE_URL" 2>&1 | tee /tmp/apk-build-final.log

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
  echo "🌐 Phone browser test: ${API_BASE_URL}/api/health"
  echo "   Should show: {\"status\":\"ok\"}"
else
  echo ""
  echo "❌ Build failed. Check errors:"
  tail -50 /tmp/apk-build-final.log | grep -i "error\|fail" -A 2 -B 2 || tail -30 /tmp/apk-build-final.log
  exit 1
fi
