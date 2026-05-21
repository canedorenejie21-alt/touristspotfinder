# Tourism Guide PH

Tourism Guide PH is a Philippine tourism guide system with a FastAPI backend, PostgreSQL/Neon database, and Flutter mobile app. Users create an account with email/password before entering the system.

## Features

- Email/password sign up and log in with JWT sessions
- PostgreSQL database through Neon
- Interactive destination map and nearest-place lookup
- Visit pins, ratings, comments, photo uploads, analytics, and recommendations
- Flutter mobile app plus web interface served by FastAPI

## Quick Start

```bash
cd /home/suwang/Philippine_tourism_guide_system
cp backend_fastapi/.env.example backend_fastapi/.env
```

Edit `backend_fastapi/.env` and set:

```env
JWT_SECRET=replace-with-random-secret
DATABASE_URL=postgresql://USER:PASSWORD@HOST.neon.tech/DBNAME?sslmode=require
```

Start the backend:

```bash
./start-backend.sh
```

Or run the backend manually:

```bash
cd backend_fastapi
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Open:

- Web app: http://localhost:8000/
- API docs: http://localhost:8000/docs
- Health check: http://localhost:8000/api/health

The health check should show:

```json
"database": "postgresql"
```

## Main API

- `POST /api/auth/register`
- `POST /api/auth/login-manual`
- `POST /api/auth/logout`
- `GET /api/session`
- `GET /api/locations`
- `GET /api/nearest`
- `GET /api/recommendations`
- `GET /api/analytics`
- `GET/POST /api/visits`
- `GET/POST /api/feedback`
- `GET/POST /api/comments`
- `GET/POST /api/photos`

Write routes require:

```text
Authorization: Bearer <jwt-token>
```

## Project Structure

```text
.
├── backend_fastapi/          # FastAPI API, SQLAlchemy models, Neon connection
│   ├── app/
│   ├── data/db.json          # Seed data for first database startup
│   └── requirements.txt
├── frontend_flutter/         # Flutter mobile app
├── public/                   # Web frontend served by FastAPI
├── docs/                     # Backend milestone notes
├── render.yaml               # Render deployment config
├── start-backend.sh          # Local backend startup script
└── README.md
```

## Mobile App

For same-WiFi testing, start the backend on your computer, then build the APK with:

```bash
./build-final-apk.sh
```

The mobile app now shows a separate login/signup page first. Users must create an account or log in before entering the tourism guide.
