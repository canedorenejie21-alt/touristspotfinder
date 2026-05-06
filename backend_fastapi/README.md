# FastAPI Backend

This service replaces the original Node.js backend with FastAPI while keeping the same route structure.

## Features

- Same `/api/...` endpoints as the original app
- JWT-based session flow for the Flutter client
- Firebase-ready persistence and storage support
- Local JSON/file fallback for development before Firebase credentials are added

## Run locally

```bash
cd backend_fastapi
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

## Firebase mode

Set these in `.env`:

```env
USE_FIREBASE=true
FIREBASE_CREDENTIALS_PATH=/absolute/path/to/service-account.json
FIREBASE_STORAGE_BUCKET=your-project.appspot.com
JWT_SECRET=replace-this
```

Then seed Firestore from the migrated JSON data if you want the existing sample content:

```bash
cd backend_fastapi
source .venv/bin/activate
FIREBASE_CREDENTIALS_PATH=/absolute/path/to/service-account.json python scripts/seed_firestore.py
```

## Local fallback mode

If `USE_FIREBASE=false`, the API still runs using:

- `data/db.json` for structured data
- `uploads/` for photo files

That makes the rebuilt stack runnable immediately while Firebase credentials are being prepared.
