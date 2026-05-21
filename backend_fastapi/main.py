"""Compatibility ASGI entrypoint for uvicorn.

This lets `uvicorn main:app` work when run from inside `backend_fastapi`.
The real FastAPI application lives in `app.main`.
"""

from app.main import app

