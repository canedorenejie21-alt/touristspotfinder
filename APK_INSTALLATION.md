# APK Installation Guide for Android

## 🎯 Quick Summary

Your Flutter app will be built as an **APK** (Android Package) that you can install on any Android phone. The app connects to your FastAPI backend running on your computer.

---

## 📋 Prerequisites

### On Your Computer (Development Machine)
- ✅ Flutter SDK installed
- ✅ Android SDK (comes with Flutter)
- ✅ USB cable (for direct install) OR network share (for copying APK)

### On Your Android Phone
- Android 8.0+ (Oreo) recommended
- Enable "Developer Options" (optional, for USB install)
- Enable "Install from unknown sources" (for sideloading)

---

## 🔧 Step-by-Step: Build & Install

### **Step 1: Update API URL (Critical!)**

The app needs to know where your backend is running. We'll use your computer's local IP address.

**Find your computer's IP:**
```bash
# Linux/Mac
hostname -I

# Windows (if using WSL)
ipconfig | grep IPv4

# Output example: 192.168.1.100
```

**Edit the Flutter config file:**
```bash
nano frontend_flutter/lib/src/api_service.dart
```

**Change line 22 from:**
```dart
defaultValue: 'http://localhost:8000',
```

**To (replace with your actual IP):**
```dart
defaultValue: 'http://192.168.1.100:8000',  // YOUR IP HERE
```

**Save** (`Ctrl+O`, `Enter`, `Ctrl+X` in nano)

---

### **Step 2: Start Your Backend Server**

Your FastAPI backend must be running and accessible on your network:

```bash
cd backend_fastapi
source .venv/bin/activate

# Start on all interfaces (0.0.0.0), not just localhost
uvicorn app.main:app --host 0.0.0.0 --port 8000
```

**Keep this terminal open** - the server must stay running.

**Test from another device (optional):**
- On your phone's browser, go to: `http://192.168.1.100:8000/api/health`
- Should show: `{"status":"ok","date":"..."}`

---

### **Step 3: Build the APK**

In a **new terminal** (keep backend running in first terminal):

```bash
cd frontend_flutter

# Install dependencies (first time only)
flutter pub get

# Build release APK (optimized, smaller)
flutter build apk --release
```

**Build time:** 5-10 minutes (first build takes longer due to compilation).

**Output location:**
```
frontend_flutter/build/app/outputs/flutter-apk/app-release.apk
```

**Verify APK exists:**
```bash
ls -lh frontend_flutter/build/app/outputs/flutter-apk/app-release.apk
# Should show ~20-50MB file
```

---

### **Step 4: Transfer APK to Your Phone**

**Method A: USB Transfer (Recommended)**
```bash
# Connect phone via USB
# On Android, set USB mode to "File Transfer" or "MTP"

# Copy APK to phone
cp frontend_flutter/build/app/outputs/flutter-apk/app-release.apk /sdcard/Downloads/

# Or use adb (if USB debugging enabled):
adb frontend_flutter/build/app/outputs/flutter-apk/app-release.apk /sdcard/Downloads/
```

**Method B: Email/Cloud**
- Email the APK to yourself (Gmail allows APK attachments)
- Upload to Google Drive/Dropbox, download on phone
- Use a file sharing app (ShareIt, Xender)

**Method C: Direct Install via ADB**
```bash
# Enable USB debugging on phone (Settings → About → Tap Build# 7 times → Developer Options → USB Debugging)
# Connect phone
adb devices  # Should list your device

# Install directly
adb install frontend_flutter/build/app/outputs/flutter-apk/app-release.apk
```

---

### **Step 5: Install APK on Phone**

1. **Open File Manager** on your phone
2. Navigate to **Downloads** folder
3. Tap **app-release.apk**
4. If prompted: **Settings → Allow install from unknown sources** (temporarily enable)
5. Tap **Install**
6. Wait for installation
7. Open **Tourism Guide PH** from app drawer

---

### **Step 6: First Run**

1. **Open the app** - Should show the Tourism Guide PH interface with background image
2. **Grant location permission** when prompted (for GPS features)
3. **Browse locations** - Map should show 10 Philippine destinations
4. **Test login:**
   - Create manual account (name, email, password)
   - Log out
   - Log back in with same credentials
   - OR try Google/Facebook login (if OAuth configured)

---

## 🐛 Troubleshooting

### "App won't install"
- **Error: "App not installed"** → Uninstall any previous version first
- **Error: "Parse error"** → APK corrupted; rebuild
- **Android version too old?** → Min SDK is 21 (Android 5.0); should work on Android 8+

### "Can't connect to backend"
- **Phone and computer on same WiFi?** Must be on same network
- **Firewall blocking?** Allow port 8000:
  ```bash
  sudo ufw allow 8000/tcp
  ```
- **Backend bound to localhost only?** Ensure you started uvicorn with `--host 0.0.0.0`
- **IP changed?** Re-run `hostname -I` and verify IP
- **Test connection:** Phone browser → `http://YOUR_IP:8000/api/health`

### "Build fails"
```bash
# Clean and rebuild
flutter clean
flutter pub get
flutter build apk --release
```

### "APK too large (~100MB+)"
- This is normal first build (includes Flutter engine)
- Subsequent builds are smaller (~20-30MB)
- Use `--split-per-abi` to create smaller architecture-specific APKs:
  ```bash
  flutter build apk --release --split-per-abi
  ```

### "Location permission denied"
- Go to phone Settings → Apps → Tourism Guide PH → Permissions → Location → Allow
- GPS requires HTTPS in production; on local network, `http://IP:8000` is allowed

---

## 📲 Alternative: Install via `flutter run` (Easier for Testing)

If you want to quickly test on your phone without building APK manually:

```bash
# Connect phone via USB with USB debugging ON
flutter devices  # Should show your device

# Run directly (auto-installs)
flutter run --release

# Or debug mode (hot reload):
flutter run
```

**Pros:** Instant install, auto-updates on code changes  
**Cons:** Requires USB connection each time

---

## 🔄 Update APK After Code Changes

1. Make code changes
2. Rebuild: `flutter build apk --release`
3. Copy new APK to phone
4. Uninstall old app first (to avoid signature mismatch)
5. Install new APK

**Tip:** Use version codes in `pubspec.yaml`:
```yaml
version: 1.0.1+2  # (versionName+versionCode)
```
Increase `+2` to `+3` for each update.

---

## 🌍 Production APK (For Publishing)

When ready to publish to Google Play Store:

```bash
# 1. Update version in pubspec.yaml
version: 1.0.0+1  # Major.Minor.Patch+Buil

# 2. Generate keystore (one-time)
keytool -genkey -v -keystore ~/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload

# 3. Configure Flutter to use keystore
# Create android/key.properties:
echo 'storeFile=/home/user/upload-keystore.jks' > android/key.properties
echo 'storePassword=YOUR_KEYSTORE_PASSWORD' >> android/key.properties
echo 'keyAlias=upload' >> android/key.properties
echo 'keyPassword=YOUR_KEY_PASSWORD' >> android/key.properties

# 4. Build signed APK/AAB
flutter build appbundle --release  # For Play Store
# OR
flutter build apk --release --split-per-abi  # For direct download

# 5. Upload to Google Play Console
```

---

## 📊 APK Size & What's Included

| Build Type | Size | Use Case |
|------------|------|----------|
| Debug (`flutter run`) | ~100MB | Development, testing |
| Release APK (`--release`) | ~25MB | Direct install, sideloading |
| App Bundle (AAB) | ~15MB | Google Play Store (optimized per device) |
| Split APKs (`--split-per-abi`) | ~8-12MB each | Smaller downloads per architecture |

---

## 🎯 Quick Commands Reference

```bash
# 1. Check Flutter installation
flutter doctor

# 2. Update API URL manually
nano frontend_flutter/lib/src/api_service.dart

# 3. Get dependencies
flutter pub get

# 4. Build APK
flutter build apk --release

# 5. Find APK
ls -lh frontend_flutter/build/app/outputs/flutter-apk/

# 6. Copy to phone (USB)
adb push frontend_flutter/build/app/outputs/flutter-apk/app-release.apk /sdcard/Downloads/

# 7. Install via adb
adb install frontend_flutter/build/app/outputs/flutter-apk/app-release.apk

# 8. Or just run directly on connected device
flutter run --release
```

---

## ✅ Verification Checklist

Before installing on your phone:

- [ ] Backend server running: `uvicorn app.main:app --host 0.0.0.0 --port 8000`
- [ ] Phone and computer on **same WiFi network**
- [ ] Firewall allows port 8000
- [ ] `api_service.dart` updated with your computer's IP (not localhost)
- [ ] Flutter dependencies installed: `flutter pub get`
- [ ] APK builds successfully: `flutter build apk --release`
- [ ] APK file exists and size > 10MB
- [ ] Phone has enough storage space (~50MB recommended)

---

## 📱 Post-Installation Test

Once app is installed:

1. **Open Tourism Guide PH**
2. **Check map** - Should show 10 locations (pins)
3. **Try GPS** - Tap "Find My Location" (allow permission)
4. **Create account** - Fill form → "Create Account" → Success!
5. **Upload photo** - Select location → Pick image → Upload
6. **Logout & login** - Verify session works

**If anything fails:**
- Check phone browser: `http://YOUR_IP:8000/api/locations` → Should show JSON
- If that works, but app doesn't → IP configured incorrectly in app
- If browser also fails → Network/firewall issue

---

## 🚀 One-Command Build Script

We created `build-apk.sh` that automates everything:

```bash
./build-apk.sh
```

It will:
1. Detect your computer's IP
2. Update `api_service.dart` automatically
3. Install Flutter dependencies
4. Build the APK
5. Tell you where the APK is located

**Run it:**
```bash
cd /home/suwang/Philippine_tourism_guide_system
./build-apk.sh
```

---

## 🎉 You're Ready!

After following these steps, you'll have the app installed on your Android phone. The beautiful background image will display, and all features (map, login, photos, GPS) will work as long as your computer (running the backend) is on the same WiFi.

**Need help?** Check:
- Backend logs for errors
- Phone browser can reach `http://YOUR_IP:8000/api/health`
- Flutter build output for compilation errors

**Your fully functional Tourism Guide PH app - ready for your phone!** 📱🏝️
