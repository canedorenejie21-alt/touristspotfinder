# Tourism Guide PH

A public-facing, user-centered tourism guide system for the Philippines with **real OAuth 2.0 authentication**. The system supports Google/Facebook login, photo uploads, visit pins, ratings, comments, analytics, and smart recommendations.

## 🚀 Quick Start

### Recommended: FastAPI Backend (Real OAuth)

```bash
cd backend_fastapi

# First-time setup
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

# Configure OAuth credentials (see OAuth Setup Guide)
cp .env.production .env  # or .env.example for minimal
# Edit .env: add GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET, FACEBOOK_APP_ID, FACEBOOK_APP_SECRET, JWT_SECRET

# Start server
./start-oauth.sh
# or: uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Open: **http://localhost:8000/**

**For production deployment:** See `PRODUCTION_DEPLOYMENT.md`  
**OAuth setup:** See `backend_fastapi/OAUTH_SETUP.md`

---

## Features

- Interactive Leaflet map with all Philippine tourist destinations
- **Hybrid authentication**: Manual email/password OR Google/Facebook OAuth 2.0
- Account linking: Same email automatically linked across manual and social logins
- GPS-based nearest tourist spot finder
- Google Maps route planning from current location
- Star ratings and feedback system
- Live community comments feed
- Tourist photo uploads with gallery
- Visitor analytics (visits by region, ratings breakdown)
- Top 5 smart recommendations algorithm
- PWA-ready with service worker
- Deployment config for Render.com

---

## Two Backend Options

| Feature | FastAPI (Recommended) | Node.js (Legacy) |
|---------|----------------------|------------------|
| **Auth** | Hybrid: Manual + Google/Facebook OAuth 2.0 with account linking | Simulated demo login |
| **Security** | JWT tokens, HTTPS enforcement, bcrypt passwords | Cookie-based sessions |
| **Production** | ✅ Ready with Render config | ❌ Not recommended |
| **Dependencies** | Python 3.9+, pip | Node.js only (built-in) |
| **Data** | JSON file or Firebase | JSON file only |
| **Port** | 8000 | 3000 |

**Use FastAPI for any real deployment.** The Node.js backend is kept only for reference/backwards compatibility.

---

## API Endpoints (FastAPI)

All authenticated endpoints require: `Authorization: Bearer <jwt-token>`

| Endpoint | Method | Auth | Description |
|----------|--------|------|-------------|
| `/api/health` | GET | No | Health check |
| `/api/session` | GET | No | Current session info |
| `/api/auth/google` | GET | No | Initiate Google OAuth |
| `/api/auth/facebook` | GET | No | Initiate Facebook OAuth |
| `/api/auth/callback` | GET | No | OAuth callback handler |
| `/api/locations` | GET | No | List all tourist spots |
| `/api/locations?region=Luzon` | GET | No | Filter by region |
| `/api/nearest?lat=X&lng=Y` | GET | No | Find nearest spot |
| `/api/recommendations` | GET | No | Top 5 recommended spots |
| `/api/analytics` | GET | No | Visit statistics & charts |
| `/api/visits` | GET | No | All visit pins |
| `/api/visits` | POST | ✅ | Create visit pin |
| `/api/feedback` | GET | No | All feedback |
| `/api/feedback` | POST | ✅ | Submit rating |
| `/api/comments` | GET | No | All comments |
| `/api/comments` | POST | ✅ | Post comment |
| `/api/photos` | GET | No | Photo gallery |
| `/api/photos` | POST | ✅ | Upload photo |
| `/api/summary` | GET | No | Combined analytics + recs |

---

## Environment Variables

### Development (`.env`)
```env
NODE_ENV=development
API_HOST=0.0.0.0
API_PORT=8000
FRONTEND_ORIGINS=*
JWT_SECRET=<random-64-char-hex>
GOOGLE_CLIENT_ID=<from-google-console>
GOOGLE_CLIENT_SECRET=<from-google-console>
FACEBOOK_APP_ID=<from-fb-developers>
FACEBOOK_APP_SECRET=<from-fb-developers>
OAUTH_REDIRECT_URI=http://localhost:8000/api/auth/callback.html
ALLOWED_OAUTH_REDIRECTS=http://localhost:8000/api/auth/callback.html
```

### Production (`.env` on server or Render environment)
```env
NODE_ENV=production
JWT_SECRET=<strong-secret-different-from-dev>
GOOGLE_CLIENT_ID=<same-as-dev>
GOOGLE_CLIENT_SECRET=<same-as-dev>
FACEBOOK_APP_ID=<same-as-dev>
FACEBOOK_APP_SECRET=<same-as-dev>
PRODUCTION_ORIGINS=https://yourdomain.com
PRODUCTION_OAUTH_REDIRECT_URI=https://yourdomain.com/api/auth/callback.html
PRODUCTION_ALLOWED_REDIRECTS=https://yourdomain.com/api/auth/callback.html
USE_FIREBASE=true  # Recommended for photo persistence
FIREBASE_CREDENTIALS_PATH=/path/to/service-account.json
FIREBASE_STORAGE_BUCKET=your-project.appspot.com
```

**Note:** In production, `FRONTEND_ORIGINS` is overridden by `PRODUCTION_ORIGINS`. OAuth redirect falls back to production URLs when `NODE_ENV=production`.

---

## Project Structure

```
.
├── backend_fastapi/          # Production-ready Python API
│   ├── app/
│   │   └── main.py           # FastAPI app with OAuth routes
│   ├── .env                  # Local dev config (gitignored)
│   ├── .env.production       # Production template (DO NOT commit with secrets)
│   ├── .env.example          # Public example
│   ├── requirements.txt      # Python dependencies
│   ├── OAUTH_SETUP.md        # OAuth configuration guide
│   ├── data/                 # Local JSON database (dev only)
│   └── uploads/              # Local photo storage (dev only)
├── public/                   # Frontend static files (served by FastAPI)
│   ├── index.html
│   ├── css/styles.css
│   ├── js/app.js            # Main JavaScript (OAuth popup flow)
│   ├── manifest.json        # PWA manifest
│   ├── service-worker.js    # PWA service worker
│   └── uploads/             # Photo uploads (ephemeral)
├── frontend_flutter/         # Flutter mobile app
│   └── lib/src/api_service.dart
├── render.yaml              # Render.com deployment config (FastAPI)
├── start-oauth.sh           # Dev startup script
├── PRODUCTION_DEPLOYMENT.md # Complete deployment checklist
├── README.md               # This file
└── package.json            # Legacy Node.js (not used in production)
```

---

## Deployment

### Render.com (Recommended)

1. **Push to GitHub**
2. **Create Render Web Service**
   - Connect GitHub repository
   - Render auto-detects `render.yaml`
3. **Add Environment Variables** in Render dashboard:
   - All variables from `.env.production`
   - Mark secrets (JWT, OAuth credentials) as "Secret"
4. **Deploy**
5. **Configure OAuth Providers** with your Render URL:
   - Google: Add `https://your-service.onrender.com/api/auth/callback.html`
   - Facebook: Add same URL
6. **Done!**

**Detailed guide:** `PRODUCTION_DEPLOYMENT.md`

### Local Development

```bash
cd backend_fastapi
source .venv/bin/activate
./start-oauth.sh development
```

---

## OAuth Configuration

Real OAuth 2.0 requires credentials from:

1. **Google Cloud Console** - Get Client ID & Secret
2. **Facebook Developers** - Get App ID & Secret

Add these to your `.env` file, then use `.env.production` for deployment.

**Complete guide:** `backend_fastapi/OAUTH_SETUP.md`

---

## Data Storage Options

### Local JSON (Development)
- Data stored in `backend_fastapi/data/db.json`
- Photos in `public/uploads/`
- **Warning:** Render's filesystem is ephemeral - data lost on redeploy

### Firebase (Production Recommended)
- Firestore for structured data (locations, visits, feedback, comments, users, photos)
- Cloud Storage for photos (persistent)
- Set in `.env`:
  ```env
  USE_FIREBASE=true
  FIREBASE_CREDENTIALS_PATH=/path/to/service-account.json
  FIREBASE_STORAGE_BUCKET=your-project.appspot.com
  ```
- Migrate data: `python scripts/seed_firestore.py`

---

## GPS / Location Permission

The app uses the browser's Geolocation API to find the user's current location.

**Important:** Geolocation requires a **secure context** (HTTPS) in production. On HTTP (localhost), it works for development.

If GPS doesn't work:
- Ensure you're accessing via `https://` in production
- Check browser permissions (click lock icon → allow location)
- On mobile, ensure site is served over HTTPS

Code: `public/js/app.js:384-388` (HTTPS check)

---

## Development Notes

- Frontend: Vanilla JS, no framework. HTML/CSS/JS in `public/`
- Backend: FastAPI (async Python) with JWT authentication
- Map: Leaflet.js with OpenStreetMap tiles
- Charts: Chart.js
- OAuth: Authorization Code Flow with PKCE-ready structure
- Security: State validation, nonce (Google), HTTPS enforcement
- PWA: Service worker caches shell, manifest enables install

---

## Contributing

This is a capstone project. For major changes:
1. Test locally with OAuth configured
2. Update `PRODUCTION_DEPLOYMENT.md` if deployment process changes
3. Document new environment variables
4. Update OAuth flow documentation if endpoints change

---

## License

MIT
