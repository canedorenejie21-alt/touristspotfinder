#!/bin/bash
# Setup Flutter APK build with correct API URL

echo "=========================================="
echo "Tourism Guide PH - APK Builder"
echo "=========================================="
echo ""

if [ -z "$API_BASE_URL" ]; then
  # Get the computer's IP address (non-loopback) for local testing builds.
  IP=$(hostname -I | awk '{print $1}')

  if [ -z "$IP" ]; then
    echo "❌ Could not detect IP address."
    echo "Set API_BASE_URL to your deployed backend, for example:"
    echo "API_BASE_URL=https://your-service.onrender.com ./build-apk.sh"
    exit 1
  fi

  API_BASE_URL="http://${IP}:8000"
  echo "✅ Detected your computer's IP: $IP"
  echo ""
  echo "This local IP will be used in the APK for same-WiFi testing."
  echo "For a published app, use: API_BASE_URL=https://your-service.onrender.com ./build-apk.sh"
  echo ""
else
  echo "✅ Using production API URL from API_BASE_URL"
  echo ""
fi

echo "✅ APK API URL: $API_BASE_URL"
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
flutter build apk --release --dart-define=API_BASE_URL="$API_BASE_URL"

if [ $? -eq 0 ]; then
  APK_PATH="build/app/outputs/flutter-apk/app-release.apk"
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
