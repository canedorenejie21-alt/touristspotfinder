# OAuth 2.0 Setup Guide for Real Authentication

This system now supports **real Google and Facebook OAuth 2.0** authentication. Follow these steps to enable real login.

## Overview

The system uses **OAuth 2.0 Authorization Code Flow** with:
- **Google** - OpenID Connect (email, profile)
- **Facebook** - Graph API (email, public_profile)
- **JWT tokens** for session management
- **Secure state validation** with 10-minute expiry
- **Nonce** for replay attack protection (Google)

## Prerequisites

- Python 3.9+ with virtual environment
- Ngrok or similar for HTTPS during local development (OAuth requires HTTPS in production, localhost allowed)
- Google Cloud Console account
- Facebook Developer account

---

## Step 1: Get Google OAuth Credentials

1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Create a new project or select existing: **"Philippines Tourism Guide"**
3. Enable the **Google+ API** (or "People API"):
   - Navigate to **APIs & Services > Library**
   - Search for "Google+" API or "People API"
   - Click **Enable**
4. Configure OAuth consent screen:
   - Go to **APIs & Services > OAuth consent screen**
   - Choose **External** (if testing with multiple users)
   - Fill in:
     - App name: `Tourism Guide PH`
     - User support email: your email
     - Developer contact: your email
   - Save and continue
   - **Scopes**: Add `openid`, `email`, `profile`
   - Add test users (if in testing mode): your Gmail address
   - Publish the app (if ready) or keep in testing
5. Create OAuth 2.0 credentials:
   - Go to **APIs & Services > Credentials**
   - Click **Create Credentials > OAuth 2.0 Client ID**
   - Application type: **Web application**
   - Name: `Tourism Guide Web Client`
    - Authorized redirect URIs (add these):
      ```
      http://localhost:8000/api/auth/callback.html      (development)
      https://yourdomain.com/api/auth/callback.html     (production, replace with your domain)
      ```
    - Click **Create**
6. Copy the generated credentials:
   - **Client ID** → `GOOGLE_CLIENT_ID`
   - **Client Secret** → `GOOGLE_CLIENT_SECRET`

---

## Step 2: Get Facebook OAuth Credentials

1. Go to [Facebook Developers](https://developers.facebook.com/)
2. Click **My Apps > Create App**
3. Choose **"Consumer"** type
4. Fill in:
   - App name: `Tourism Guide PH`
   - Contact email: your email
   - Click **Create App**
5. In the dashboard, go to **Settings > Basic**
   - Copy **App ID** → `FACEBOOK_APP_ID`
   - Copy **App Secret** → `FACEBOOK_APP_SECRET`
6. Add **Facebook Login** product:
   - Click **+ Add Product** → **Facebook Login** → **Set Up**
   - Choose **Web**
7. Configure OAuth settings:
   - Client OAuth Settings:
      - Valid OAuth Redirect URIs:
        ```
        http://localhost:8000/api/auth/callback.html      (development)
        https://yourdomain.com/api/auth/callback.html     (production)
        ```
      - Login from Devices: **No**
     - Use Strict Mode for Redirect URIs: **Yes**
   - Click **Save Changes**
8. Make your app **Live** (or add test users in Development mode):
   - Go to **App Review > Make your app public?**
   - Toggle **Yes**
   - Or add test users under **Roles > Test Users**

---

## Step 3: Configure Environment Variables

Edit `backend_fastapi/.env` with your credentials:

```bash
cd /home/suwang/Philippine_tourism_guide_system/backend_fastapi

# Generate a secure JWT secret
python3 -c "import secrets; print(secrets.token_hex(32))"
# Copy the output

# Edit .env file with your credentials:
nano .env
```

Required variables:

```env
# API Configuration
API_HOST=0.0.0.0
API_PORT=8000
FRONTEND_ORIGINS=*

# JWT (already generated)
JWT_SECRET=<paste-your-generated-secret-here>

# Google OAuth
GOOGLE_CLIENT_ID=<your-google-client-id>
GOOGLE_CLIENT_SECRET=<your-google-client-secret>

# Facebook OAuth
FACEBOOK_APP_ID=<your-facebook-app-id>
FACEBOOK_APP_SECRET=<your-facebook-app-secret>

# Development redirect URIs (localhost)
OAUTH_REDIRECT_URI=http://localhost:8000/api/auth/callback.html
ALLOWED_OAUTH_REDIRECTS=http://localhost:8000/api/auth/callback.html,http://localhost:3000/api/auth/callback.html

# Production redirect URIs (set when deploying)
# PRODUCTION_OAUTH_REDIRECT_URI=https://yourdomain.com/api/auth/callback.html
# PRODUCTION_ALLOWED_REDIRECTS=https://yourdomain.com/api/auth/callback.html
# PRODUCTION_ORIGINS=https://yourdomain.com

# Firebase optional (keep false if not using)
USE_FIREBASE=false
FIREBASE_CREDENTIALS_PATH=
FIREBASE_STORAGE_BUCKET=
```

**Important**: The `ALLOWED_OAUTH_REDIRECTS` must include every URI that users will be redirected to after authentication.

---

## Step 4: Install Dependencies

```bash
cd /home/suwang/Philippine_tourism_guide_system/backend_fastapi
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

---

## Step 5: Start the FastAPI Server

```bash
cd /home/suwang/Philippine_tourism_guide_system/backend_fastapi
source .venv/bin/activate
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

You should see:
```
Uvicorn running on http://0.0.0.0:8000
```

The server now:
- Serves the frontend at `http://localhost:8000/`
- Provides API endpoints at `http://localhost:8000/api/`
- Handles OAuth at `/api/auth/google`, `/api/auth/facebook`, `/api/auth/callback.html`

---

## Step 6: Test OAuth Locally

1. Open http://localhost:8000/
2. Click "Continue with Google" or "Continue with Facebook"
3. A popup window opens
4. Sign in with your account (must be test user if OAuth app is in development mode)
5. Authorize the app
6. Popup closes, you see "Signed in successfully"
7. Your initials appear in top-right corner
8. Upload/pin/comment buttons are enabled

**If login fails:**
- Check browser console for errors
- Verify `http://localhost:8000/api/auth/callback.html` is in your OAuth app's redirect list
- Ensure your Google/Facebook account is added as a test user (if app not live)
- Check server logs for error messages

---

## Step 7: Production Deployment

When ready to deploy to production (e.g., Render):

### 7.1 Create Production Environment File

```bash
cd /home/suwang/Philippine_tourism_guide_system/backend_fastapi
cp .env.production .env
nano .env
```

Update production variables:

```env
NODE_ENV=production
JWT_SECRET=<generate-new-secret-with-python3 -c "import secrets; print(secrets.token_hex(32))">
GOOGLE_CLIENT_ID=<same-as-dev>
GOOGLE_CLIENT_SECRET=<same-as-dev>
FACEBOOK_APP_ID=<same-as-dev>
FACEBOOK_APP_SECRET=<same-as-dev>

# Production domain (replace with your actual domain)
PRODUCTION_ORIGINS=https://yourdomain.com
PRODUCTION_OAUTH_REDIRECT_URI=https://yourdomain.com/api/auth/callback.html
PRODUCTION_ALLOWED_REDIRECTS=https://yourdomain.com/api/auth/callback.html

# Optional: Enable Firebase for persistent photo storage
USE_FIREBASE=true
FIREBASE_CREDENTIALS_PATH=/path/to/service-account.json
FIREBASE_STORAGE_BUCKET=your-project.appspot.com
```

### 7.2 Update OAuth Provider with Production URL

**Google Cloud Console:**
- Add `https://yourdomain.com/api/auth/callback.html` to authorized redirect URIs

**Facebook Developers:**
- Add `https://yourdomain.com/api/auth/callback.html` to Valid OAuth Redirect URIs

Wait 5-10 minutes for changes to propagate.

### 7.3 Deploy to Render

Full deployment guide: See `PRODUCTION_DEPLOYMENT.md`

Quick deploy:
```bash
# Push to GitHub
git add .
git commit -m "Ready for production"
git push origin main

# Create Render Web Service
# - Connect GitHub repo
# - render.yaml auto-configures
# - Add environment variables in Render dashboard
# - Deploy
```

---

## Step 8: Post-Deployment Verification

1. Visit `https://yourdomain.com`
2. Click Google/Facebook login
3. Complete OAuth flow
4. Should redirect back and show signed-in state
5. Test photo upload, visit pin, feedback, comments
6. Check GPS works (requires HTTPS)
7. Verify charts load

Check logs if errors occur:
```bash
render logs -s tourism-guide-ph-api
```

---

## 🔒 Security Notes

- **JWT_SECRET**: Minimum 32 random characters, rotate periodically
- **HTTPS**: Mandatory in production (automatically enforced with middleware)
- **CORS**: Set to specific domain(s), not `*`
- **State validation**: 10-minute expiry, stored server-side
- **Nonce**: Used for Google OAuth replay protection
- **Redirect validation**: Whitelist prevents open redirect attacks
- **Session tokens**: 30-day expiry, stored in HttpOnly cookie (server mode) or localStorage (client mode)

---

## 🎯 Summary

- Development: `http://localhost:8000` + OAuth credentials for localhost
- Production: `https://yourdomain.com` + OAuth credentials for your domain
- Use `NODE_ENV=production` to auto-switch configurations
- All redirects validated against environment-specific whitelist

**Need help?** Check `PRODUCTION_DEPLOYMENT.md` for complete production checklist.

### "OAuth not configured" error
- Ensure `.env` has correct `GOOGLE_CLIENT_ID` and `FACEBOOK_APP_ID`
- Restart the server after editing `.env`

### "Redirect URI mismatch" error from Google/Facebook
- Verify redirect URIs in Google/Facebook developer console exactly match:
  - `http://localhost:8000/api/auth/callback.html` (development)
  - `https://yourdomain.com/api/auth/callback.html` (production)
- They must be **exact**, including `.html` extension
- Also check `ALLOWED_OAUTH_REDIRECTS` or `PRODUCTION_ALLOWED_REDIRECTS` in .env match exactly

### "Invalid state" or "Expired OAuth state"
- State expires after 10 minutes
- Popup blockers may prevent communication
- Ensure browser allows popups from localhost

### "Invalid ID token" from Google
- Ensure `GOOGLE_CLIENT_ID` matches the OAuth client ID
- The ID token must be verified with the correct client ID

### "Failed to verify Facebook token"
- Ensure App ID and App Secret are correct
- App must be in Live mode or you must be listed as a test user

### CORS errors
- Ensure `FRONTEND_ORIGINS=*` or list your frontend origins
- For production, set specific origins (e.g., `https://yourdomain.com`)

### Cookies blocked
- Both frontend and API must be on same origin (using FastAPI serves both)
- If using separate ports, ensure CORS is configured

---

## Architecture Summary

```
┌─────────────────────────────────────────────┐
│  FastAPI Server (port 8000)                │
│  ├─ Serves static frontend (/, /js/*, /css/*)│
│  ├─ API endpoints (/api/*)                 │
│  ├─ OAuth routes:                           │
│  │   GET /api/auth/google → Redirect       │
│  │   GET /api/auth/facebook → Redirect     │
│  │   GET /api/auth/callback → Handle code │
│  └─ JWT authentication for all POST routes │
└─────────────────────────────────────────────┘
         ↑                        ↑
         │                        │
    Frontend (browser)      OAuth Providers
```

---

## Optional: Firebase Integration

For cloud data persistence and photo storage:

1. Create Firebase project at https://console.firebase.google.com/
2. Generate service account key (JSON)
3. Set in `.env`:
   ```env
   USE_FIREBASE=true
   FIREBASE_CREDENTIALS_PATH=/path/to/service-account.json
   FIREBASE_STORAGE_BUCKET=your-project.appspot.com
   ```
4. Migrate data:
   ```bash
   python scripts/seed_firestore.py
   ```

---

## Production Deployment Checklist

- [ ] Set strong `JWT_SECRET` (minimum 32 random characters)
- [ ] Use HTTPS (set `secure` cookies)
- [ ] Restrict `FRONTEND_ORIGINS` to your domain
- [ ] Set `ALLOWED_OAUTH_REDIRECTS` to production URLs
- [ ] Enable Firebase or PostgreSQL for persistence
- [ ] Add rate limiting (e.g., `slowapi` or Redis)
- [ ] Use Redis for OAuth state store (not in-memory)
- [ ] Set up proper logging and monitoring
- [ ] Review and rotate Google/Facebook OAuth credentials
- [ ] Configure session cookie with `HttpOnly`, `Secure`, `SameSite=Strict`
- [ ] Add CSRF protection beyond state parameter
- [ ] Implement token refresh mechanism
- [ ] Add request size limits and validation

Your system now has **production-ready OAuth 2.0** authentication! 🚀
