# Tourism Guide PH - FastAPI Backend Milestone Guide

This document explains the backend milestone implementation for **Tourism Guide PH**. It is written for project presentation, teacher checking, and as a personal guide for running and understanding the system.

## 1. Project Overview

Tourism Guide PH is a tourism guide system for Philippine destinations. The system lets users browse tourist spots, view them on a map, find nearby locations, post visit pins, submit ratings and feedback, comment in the community feed, and upload travel photos.

The backend milestone focuses on converting the system into a proper **FastAPI backend** with database support, validation, documentation, and CRUD operations while keeping the existing frontend working.

## 2. Backend Requirements Completed

The backend now includes:

- **FastAPI backend** for API routes and Swagger documentation.
- **MVC-style architecture** using separated model, schema, CRUD, repository, and route/controller responsibilities.
- **SQLAlchemy models** for database tables.
- **Pydantic schemas** for request validation.
- **CRUD endpoints** for locations, visits, feedback, comments, and photos.
- **PostgreSQL/Neon database** for persistence, with SQLite as a local fallback.
- **Swagger docs** at `/docs`.
- **Validation and error handling** with frontend-friendly JSON errors.
- **requirements.txt** updated with required dependencies.
- **README.md** updated with setup and route documentation.

## 3. Folder Structure

Important backend files:

```text
backend_fastapi/
├── app/
│   ├── main.py              # FastAPI app, route handlers, auth, and API endpoints
│   ├── database.py          # PostgreSQL/SQLite SQLAlchemy engine/session setup
│   ├── models.py            # SQLAlchemy database models
│   ├── schemas.py           # Pydantic validation schemas
│   ├── crud.py              # Reusable CRUD database helpers
│   ├── repositories.py      # SQLAlchemy repository and JSON seed migration
│   └── controllers/         # Controller package marker for MVC structure
├── data/db.json             # Original seed data
├── tourism.db               # SQLite fallback database created automatically
├── requirements.txt         # Python dependencies
└── README.md                # Backend setup guide
```

Root-level entrypoint:

```text
main.py                      # Lets uvicorn main:app work from the project root
```

## 4. Architecture Explanation

The backend follows a simple MVC-style pattern:

- **Model:** `app/models.py`
  - Defines database tables using SQLAlchemy.
  - Tables include `locations`, `users`, `visits`, `feedback`, `comments`, and `photos`.

- **View / API Response:** FastAPI returns JSON responses used by the web and Flutter frontend.

- **Controller / Routes:** `app/main.py`
  - Defines the API endpoints.
  - Handles route logic, authentication checks, validation errors, and frontend static file serving.

- **Schemas:** `app/schemas.py`
  - Defines Pydantic request models.
  - Validates ratings, coordinates, email fields, comments, captions, and update payloads.

- **CRUD Layer:** `app/crud.py`
  - Contains reusable database operations such as list, update, delete, and collection replacement.

- **Repository Layer:** `app/repositories.py`
  - Connects the existing route behavior to SQLAlchemy.
  - Seeds the configured database from `data/db.json` on first startup.

## 5. Database Explanation

The system uses **PostgreSQL through Neon** when `DATABASE_URL` is configured.

Neon connection string example:

```env
DATABASE_URL=postgresql://USER:PASSWORD@HOST.neon.tech/DBNAME?sslmode=require
```

On first run, the backend creates the database tables and imports seed data from:

```text
backend_fastapi/data/db.json
```

This means the app still starts with the sample tourist destinations, users, posts, and photos, but new records are stored through SQLAlchemy in PostgreSQL/Neon. If `DATABASE_URL` is not set, the backend falls back to `backend_fastapi/tourism.db` for local development.

## 6. Main API Endpoints

Public read endpoints:

```text
GET /api/health
GET /api/session
GET /api/locations
GET /api/locations/{location_id}
GET /api/visits
GET /api/feedback
GET /api/comments
GET /api/photos
GET /api/recommendations
GET /api/analytics
GET /api/nearest?lat=14.59&lng=120.98
GET /api/summary
```

Authentication endpoints:

```text
POST /api/auth/register
POST /api/auth/login-manual
POST /api/auth/logout
GET  /api/session
```

CRUD write/update/delete endpoints:

```text
POST   /api/visits
PUT    /api/visits/{visit_id}
DELETE /api/visits/{visit_id}

POST   /api/feedback
PUT    /api/feedback/{feedback_id}
DELETE /api/feedback/{feedback_id}

POST   /api/comments
PUT    /api/comments/{comment_id}
DELETE /api/comments/{comment_id}

POST   /api/photos
DELETE /api/photos/{photo_id}

PUT    /api/locations/{location_id}
DELETE /api/locations/{location_id}
```

Most write, update, and delete routes require:

```text
Authorization: Bearer <accessToken>
```

## 7. How To Run The System

From the backend folder:

```bash
cd backend_fastapi
source .venv/bin/activate
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Or from the project root:

```bash
uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

Open the system:

```text
http://localhost:8000/
```

Open Swagger documentation:

```text
http://localhost:8000/docs
```

Health check:

```text
http://localhost:8000/api/health
```

## 8. Swagger Docs

FastAPI automatically generates Swagger documentation.

Use:

```text
http://localhost:8000/docs
```

This page shows the available API routes, request bodies, parameters, and responses. It can also be used to test routes directly from the browser.

## 9. Validation And Error Handling

Validation is handled by Pydantic schemas and FastAPI.

Examples:

- Rating must be between `1` and `5`.
- Latitude must be between `-90` and `90`.
- Longitude must be between `-180` and `180`.
- Email must be a valid email format.
- Comment and feedback message cannot be empty.
- Photo upload requires an image payload.

Errors are returned in a consistent JSON format:

```json
{
  "error": "Message explaining what went wrong"
}
```

This format is easier for the frontend to display to users.

## 10. Photo Upload Feature

The photo upload supports:

- PNG
- JPG / JPEG
- WEBP
- Multiple image selection in the web interface
- Multiple upload queue, so users can choose photos more than once before submitting

Uploaded files are saved in:

```text
backend_fastapi/uploads/
```

Photo records are saved in the configured SQLAlchemy database and displayed in the live gallery.

## 11. Frontend Compatibility

The backend was integrated without breaking the existing frontend. Existing frontend routes were preserved:

- `/api/locations`
- `/api/visits`
- `/api/feedback`
- `/api/comments`
- `/api/photos`
- `/api/recommendations`
- `/api/analytics`
- `/api/nearest`
- `/api/session`

The web frontend is served by FastAPI from:

```text
public/
```

That is why opening `http://localhost:8000/` loads the complete web system.

## 12. Testing Checklist

Use this checklist before presenting:

1. Start the backend server.
2. Open `http://localhost:8000/`.
3. Open `http://localhost:8000/docs`.
4. Check `http://localhost:8000/api/health`.
5. Register or log in.
6. Add a visit pin.
7. Submit feedback with rating.
8. Post a comment.
9. Upload one or more photos.
10. Check that the gallery updates.
11. Check analytics/stat cards update.
12. Test `/api/locations` in the browser.

## 13. Common Troubleshooting

### Error: Could not import module main

Use one of these commands depending on your current folder:

From project root:

```bash
uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

From `backend_fastapi/`:

```bash
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

### Browser still shows old UI

Do a hard refresh:

```text
Ctrl + Shift + R
```

### Port 8000 already in use

Stop the existing server or use another port:

```bash
uvicorn app.main:app --reload --host 0.0.0.0 --port 8001
```

### Dependencies missing

Run:

```bash
cd backend_fastapi
source .venv/bin/activate
pip install -r requirements.txt
```

## 14. Short Presentation Script

This is a short explanation you can say to your teacher:

> This project is a Philippine tourism guide system. I implemented a FastAPI backend with an MVC-style structure. The backend uses SQLAlchemy models with PostgreSQL database storage through Neon. I added manual email/password authentication with JWT sessions, Pydantic schemas for validation, CRUD endpoints for the main resources, Swagger documentation, and error handling. The existing frontend still works with the same API routes, and FastAPI serves the web interface at localhost port 8000. The system supports tourist locations, map pins, feedback, comments, analytics, recommendations, and multiple photo uploads.

## 15. Summary

The backend milestone is complete because it now has:

- FastAPI API server
- MVC-style organization
- SQLAlchemy database models
- PostgreSQL/Neon database persistence
- Manual email/password authentication with JWT sessions
- Pydantic validation
- CRUD endpoints
- Swagger documentation
- Error handling
- Updated requirements and README
- Working integration with the existing web frontend
