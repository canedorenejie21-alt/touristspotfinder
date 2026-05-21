#!/bin/bash
# Start the FastAPI backend for Tourism Guide PH.

set -e

echo "=========================================="
echo "Tourism Guide PH - FastAPI Server"
echo "=========================================="
echo ""

if [ ! -f "backend_fastapi/.env" ]; then
  echo "ERROR: backend_fastapi/.env not found."
  echo "Create it from backend_fastapi/.env.example and set JWT_SECRET and DATABASE_URL."
  exit 1
fi

if [ ! -d "backend_fastapi/.venv" ]; then
  echo "Creating Python virtual environment..."
  cd backend_fastapi
  python3 -m venv .venv
  source .venv/bin/activate
  pip install -r requirements.txt
  cd ..
fi

cd backend_fastapi
source .venv/bin/activate
uvicorn app.main:app --reload --host 0.0.0.0 --port "${API_PORT:-8000}"
