#!/bin/bash
# Setup Flutter APK build with correct API URL

echo "=========================================="
echo "Tourism Guide PH - APK Builder"
echo "=========================================="
echo ""

# Get the computer's IP address (non-loopback)
IP=$(hostname -I | awk '{print $1}')

if [ -z "$IP" ]; then
  echo "❌ Could not detect IP address."
  echo "Please run: hostname -I"
  echo "Then manually edit frontend_flutter/lib/src/api_service.dart"
  exit 1
fi

echo "✅ Detected your computer's IP: $IP"
echo ""
echo "This IP will be used in the APK so your phone can reach the backend."
echo "Make sure your phone is on the same WiFi network as this computer."
echo ""

# Update api_service.dart with the IP
API_FILE="frontend_flutter/lib/src/api_service.dart"

if [ ! -f "$API_FILE" ]; then
  echo "❌ File not found: $API_FILE"
  exit 1
fi

# Backup original
cp "$API_FILE" "${API_FILE}.backup"

# Replace localhost with detected IP
sed -i "s|defaultValue: 'http://localhost:8000'|defaultValue: 'http://${IP}:8000'|g" "$API_FILE"

echo "✅ Updated $API_FILE"
echo "   New API URL: http://${IP}:8000"
echo ""

# Check if Flutter is installed
if ! command -v flutter &> /dev/null; then
  echo "❌ Flutter not found in PATH."
  echo "Install Flutter: https://flutter.dev/docs/get-started/install"
  exit 1
fi

echo "✅ Flutter detected"
echo ""

# Get Flutter dependencies
echo "Installing Flutter dependencies..."
cd frontend_flutter
flutter pub get
if [ $? -ne 0 ]; then
  echo "❌ flutter pub get failed"
  exit 1
fi

echo "✅ Dependencies installed"
echo ""

# Build APK
echo "Building APK (this may take 5-10 minutes)..."
flutter build apk --release

if [ $? -eq 0 ]; then
  APK_PATH="frontend_flutter/build/app/outputs/flutter-apk/app-release.apk"
  echo ""
  echo "✅ APK built successfully!"
  echo ""
  echo "📦 APK Location:"
  echo "   $(pwd)/$APK_PATH"
  echo ""
  echo "📲 Install on your phone:"
  echo "   1. Copy the APK file to your phone (USB, email, or cloud)"
  echo "   2. On your phone, open the APK file"
  echo "   3. Allow 'Install from unknown sources' if prompted"
  echo "   4. Tap Install"
  echo "   5. Open 'Tourism Guide PH' from your app drawer"
  echo ""
  echo "🌐 Before using:"
  echo "   Make sure your backend is running:"
  echo "   cd backend_fastapi && source .venv/bin/activate && uvicorn app.main:app --host 0.0.0.0 --port 8000"
  echo ""
  echo "📋 Alternative: Use 'flutter run' to directly install on connected device"
else
  echo "❌ Build failed. Check errors above."
  exit 1
fi
