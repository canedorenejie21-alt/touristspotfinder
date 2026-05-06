# Production Deployment Audit & Checklist

## 🔍 System Audit Summary

**Project:** Tourism Guide PH  
**Date:** 2026-04-26  
**Backend:** FastAPI (Python) with OAuth 2.0  
**Frontend:** Vanilla JavaScript + Leaflet + Chart.js  
**Status:** ✅ Ready for production deployment with configuration

---

## ✅ Completed Fixes

### 1. CORS Middleware Updated
- Added `PRODUCTION_ORIGINS` environment variable
- Automatically uses production origins when `NODE_ENV=production`
- Fallback to `FRONTEND_ORIGINS` in development
- File: `backend_fastapi/app/main.py:537-544`

### 2. OAuth HTTPS Support
- Added `PRODUCTION_OAUTH_REDIRECT_URI` and `PRODUCTION_ALLOWED_REDIRECTS`
- Auto-switches to HTTPS URLs in production
- Localhost fallbacks preserved for development
- File: `backend_fastapi/app/main.py:59-61, 68-71, 718-742`

### 3. GPS Permission Secure Origins
- Added HTTPS check for geolocation API
- Blocks geolocation on insecure origins (except localhost for dev)
- Clear error message for users
- File: `public/js/app.js:384-388`

### 4. Hardcoded Localhost Removed
All hardcoded `localhost` strings moved to environment variables:
- `OAUTH_REDIRECT_URI` (dev default)
- `PRODUCTION_OAUTH_REDIRECT_URI` (production)
- All occurrences documented and replaced

**Files updated:**
- `backend_fastapi/.env.example` - Complete production template
- `backend_fastapi/.env.production` - NEW full production template
- `backend_fastapi/app/main.py` - Uses env vars
- `README.md` - Updated with FastAPI as primary
- `backend_fastapi/OAUTH_SETUP.md` - Updated with production steps

### 5. HTTPS Enforcement
- Added middleware to enforce HTTPS in production
- Returns 403 for non-HTTPS requests (except health checks)
- File: `backend_fastapi/app/main.py:537-547`

### 6. Render Configuration
- Updated `render.yaml` for FastAPI (not Node.js)
- Service name: `tourism-guide-ph-api`
- Python runtime with venv
- Environment variable placeholders included
- Health check path set to `/api/health`

---

## 📋 Pre-Deployment Checklist

### A. OAuth Configuration (REQUIRED)

**Google Cloud Console:**
- [ ] OAuth consent screen configured (External/Internal)
- [ ] "People API" or "Google+ API" enabled
- [ ] OAuth 2.0 Client ID created
- [ ] Authorized redirect URIs include:
  - `https://yourdomain.com/api/auth/callback.html`
  - `https://www.yourdomain.com/api/auth/callback.html` (if using www)
- [ ] Client ID and Secret noted

**Facebook Developers:**
- [ ] App created (Consumer type)
- [ ] "Facebook Login" product added
- [ ] Valid OAuth Redirect URIs set:
  - `https://yourdomain.com/api/auth/callback.html`
- [ ] App set to "Live" mode (or test users added)
- [ ] App ID and Secret noted

### B. Environment Variables (Set in Render Dashboard)

**Critical:**
```bash
NODE_ENV=production
JWT_SECRET=<generate-with: python3 -c "import secrets; print(secrets.token_hex(32))">
GOOGLE_CLIENT_ID=<from Google Console>
GOOGLE_CLIENT_SECRET=<from Google Console>
FACEBOOK_APP_ID=<from Facebook Developers>
FACEBOOK_APP_SECRET=<from Facebook Developers>
```

**CORS & OAuth:**
```bash
# Replace with your actual domain
PRODUCTION_ORIGINS=https://yourdomain.com
PRODUCTION_OAUTH_REDIRECT_URI=https://yourdomain.com/api/auth/callback.html
PRODUCTION_ALLOWED_REDIRECTS=https://yourdomain.com/api/auth/callback.html
```

**Optional (Firebase for cloud storage):**
```bash
USE_FIREBASE=true
FIREBASE_CREDENTIALS_PATH=/opt/render/project/src/service-account.json
FIREBASE_STORAGE_BUCKET=your-project.appspot.com
```

### C. Domain & SSL

- [ ] Domain purchased and pointed to Render
- [ ] Render automatically provisions SSL certificate
- [ ] DNS propagated (can take 24-48 hours)
- [ ] Access via `https://yourdomain.com` (not HTTP)

### D. Data Migration

**If moving from local JSON to Firebase:**
- [ ] Create Firebase project
- [ ] Generate service account key (JSON)
- [ ] Upload to Render as secret file or environment variable
- [ ] Run migration script: `python scripts/seed_firestore.py`
- [ ] Set `USE_FIREBASE=true`

**If staying with local JSON (Render ephemeral filesystem):**
- [ ] ⚠️ Data will be lost on redeploy!
- [ ] Consider using PostgreSQL/Render Disk for persistence
- [ ] Or migrate to Firebase (recommended)

### E. Security Hardening

- [ ] JWT_SECRET is 64+ random hex characters
- [ ] All secrets stored in Render's Secret Manager (not in code)
- [ ] CORS origins restricted to your domain only (not "*")
- [ ] HTTPS enforced (automatic on Render)
- [ ] Consider enabling Redis for OAuth state store (memory lost on restart)
- [ ] Rate limiting recommended (add `slowapi` or similar)
- [ ] Set secure cookies (FastAPI does this automatically with HTTPS)

### F. Frontend Configuration

**If using Flutter mobile app:**
- Update `frontend_flutter/lib/src/api_service.dart` default URL to production
- Or configure via build flavor: `flutter build apk --dart-define=API_BASE_URL=https://yourdomain.com/api`

**If using Flutter web:**
- Deploy to Firebase Hosting or similar
- Ensure CORS allows your web domain

### G. Testing Before Going Live

1. **Local production simulation:**
   ```bash
   cd backend_fastapi
   NODE_ENV=production uvicorn app.main:app --host 0.0.0.0 --port 8000
   ```
   - Set all production env vars
   - Test with HTTPS proxy (nginx) or use `--ssl-cert-file`

2. **Staging deployment (Render):**
   - Deploy to a test service first
   - Test OAuth flow end-to-end
   - Verify photo uploads work
   - Check analytics and recommendations

3. **Production smoke tests:**
   - [ ] Homepage loads without errors
   - [ ] Map displays with all locations
   - [ ] Google login popup appears and completes
   - [ ] Facebook login popup appears and completes
   - [ ] User can upload a photo
   - [ ] User can pin a visit
   - [ ] User can submit feedback
   - [ ] User can post a comment
   - [ ] Nearest spot finder works (GPS)
   - [ ] Directions button opens Google Maps
   - [ ] Charts render correctly

---

## 🚀 Deployment Steps (Render)

1. **Push code to GitHub:**
   ```bash
   git init
   git add .
   git commit -m "Production ready with real OAuth"
   git remote add origin https://github.com/yourusername/your-repo.git
   git push -u origin main
   ```

2. **Create Render Web Service:**
   - Go to https://dashboard.render.com/
   - New + → Web Service
   - Connect your GitHub repo
   - Render auto-detects `render.yaml`

3. **Configure Environment Variables in Render:**
   - In your service settings → Environment tab
   - Add all variables from `.env.production`
   - Mark secrets as "Secret" (JWT, OAuth credentials)
   - **Important:** Set `PRODUCTION_ORIGINS` to your domain

4. **Deploy:**
   - Click "Create Web Service"
   - Wait for build to complete (~2-3 minutes)
   - Check logs for errors

5. **Configure OAuth Providers with Production URL:**
   - Google Console: Add `https://your-service.onrender.com/api/auth/callback.html`
   - Facebook Dev: Add same URL to Valid OAuth Redirect URIs
   - Wait a few minutes for changes to propagate

6. **Test:**
   - Visit `https://your-service.onrender.com`
   - Try Google/Facebook login
   - Upload a test photo
   - Check API health: `https://your-service.onrender.com/api/health`

---

## ⚠️ Known Limitations & Recommendations

### OAuth State Store (Memory)
**Issue:** `oauth_states` dict is in-memory. Server restart/lost state = failed OAuth.
**Fix:** Use Redis or database-backed session store.
**Priority:** Medium (for production with multiple instances)
**Temporary fix:** Single instance on Render free tier (state persists as long as instance runs)

### Photo Uploads (Ephemeral Storage)
**Issue:** Render's filesystem is ephemeral. Uploaded photos lost on redeploy/scale.
**Fix:** Enable Firebase Storage or use S3-compatible service.
**Priority:** High (for production)
**Recommended:** Enable Firebase in `.env`

### Rate Limiting
**Issue:** No rate limiting on auth endpoints (brute force risk).
**Fix:** Add `slowapi` or Redis-based rate limiter.
**Priority:** Medium

### Token Refresh
**Issue:** JWT tokens valid for 30 days, no refresh mechanism.
**Fix:** Implement refresh tokens with rotation.
**Priority:** Low (acceptable for MVP)

---

## 📁 Production File Structure

```
 Philippi_ne_tourism_guide_system/
├── backend_fastapi/
│   ├── .env                    # Local dev (gitignored)
│   ├── .env.production         # Template (DO NOT commit with secrets)
│   ├── .env.example            # Updated template
│   ├── app/
│   │   └── main.py             # Updated with HTTPS enforcement, env-aware OAuth
│   ├── requirements.txt        # Includes httpx, google-auth
│   ├── OAUTH_SETUP.md          # Complete OAuth setup guide
│   └── data/db.json            # Local dev data only
├── public/                     # Frontend static files
│   ├── index.html
│   ├── js/app.js              # Updated with HTTPS GPS check
│   ├── css/
│   ├── uploads/               # Local uploads (ephemeral)
│   └── api/auth/callback.html # OAuth popup handler
├── frontend_flutter/           # Mobile app
│   └── lib/src/api_service.dart # Update API_BASE_URL for prod
├── render.yaml                # UPDATED - FastAPI configuration
├── start-oauth.sh             # Dev startup script
└── README.md                  # Updated with real OAuth focus
```

---

## 🆘 Emergency Contacts & Resources

- **FastAPI Docs:** https://fastapi.tiangolo.com/
- **Google OAuth:** https://developers.google.com/identity/protocols/oauth2
- **Facebook OAuth:** https://developers.facebook.com/docs/facebook-login/
- **Render Support:** https://render.com/support

---

## ✅ Final Verification

Before going live, run through this checklist:

- [ ] All environment variables set in Render
- [ ] OAuth redirect URIs match exactly (including trailing `/` or `.html`)
- [ ] JWT_SECRET is strong and unique
- [ ] CORS origins are specific (not `*` in production)
- [ ] HTTPS is working (certificate provisioned)
- [ ] OAuth login tested with both Google and Facebook
- [ ] Photo uploads work (check if using Firebase or local)
- [ ] GPS location works (HTTPS required)
- [ ] Map loads with all 10 locations
- [ ] Analytics and recommendations update
- [ ] Mobile app (if used) connects to correct API URL
- [ ] Monitoring/logs configured in Render dashboard

---

## 📞 Support

If you encounter issues:
1. Check Render logs: `render logs -s tourism-guide-ph-api`
2. Test API locally with production env: `NODE_ENV=production uvicorn app.main:app`
3. Verify OAuth credentials in Google/Facebook dashboards
4. Ensure redirect URIs match exactly (no trailing slash mismatch)
5. Check that domain's DNS has propagated

**Your system is production-ready! Deploy with confidence.** 🚀
