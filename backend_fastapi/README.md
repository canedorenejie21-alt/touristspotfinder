# FastAPI Backend

Backend API for Tourism Guide PH. It uses FastAPI, SQLAlchemy, PostgreSQL/Neon, JWT sessions, and local upload storage.

## Setup

```bash
cd backend_fastapi
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
```

Set these in `.env`:

```env
JWT_SECRET=replace-with-random-secret
DATABASE_URL=postgresql://USER:PASSWORD@HOST.neon.tech/DBNAME?sslmode=require
```

Run:

```bash
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

## Database

When `DATABASE_URL` is set, the API connects to Neon PostgreSQL. Tables are created automatically. If the database is empty, seed data is imported from `data/db.json`.

If `DATABASE_URL` is not set, the backend falls back to local SQLite at `tourism.db`.

## Auth

The system uses manual email/password authentication only:

- `POST /api/auth/register`
- `POST /api/auth/login-manual`
- `POST /api/auth/logout`
- `GET /api/session`

Successful login returns a JWT token used by protected write routes.

## Health Check

```text
GET /api/health
```

Expected Neon result:

```json
{
  "status": "ok",
  "database": "postgresql"
}
```
