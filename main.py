"""Root-level ASGI entrypoint for uvicorn.

This lets `uvicorn main:app` work when run from the repository root.
The real FastAPI application lives in `backend_fastapi.app.main`.
"""

from backend_fastapi.app.main import app

